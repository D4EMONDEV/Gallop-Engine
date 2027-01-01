// Les façons de dessiner et de calculer : des shaders, ce qu'on leur donne, et les réglages qui vont avec.
import native.vulkan;
import render.vulkan.device;
import render.vulkan.memory;

let CORNER_SIZE = 32;                       // un coin : sa place, vers où il regarde, et sa place sur l'image, en nombres de 4 octets
let ITEM_SIZE = 112;                        // une forme : voir corner.glsl
let BONES_SIZE = 32;                        // les quatre os qui tirent un coin, puis la force de chacun
let SAMPLES = 4;                            // en combien de points chaque pixel est d'habitude calculé, pour des bords lisses : 1, 2, 4 ou 8

// `code` est ce que contient un fichier .spv.
method(Handle) Card.shader(code: int[]) {
    return Handle(device, vkCreateShaderModule(device.code, VkShaderModuleCreateInfo { pCode: code }), (d, c) => vkDestroyShaderModule(d, c, null));
}

// --- Regarder une image ---

// Ce qui est au-delà du bord d'une image : elle recommence ; elle recommence d'un côté à l'autre seulement, comme ce qui fait le tour ; ou son bord continue.
enum Edge { Repeats, GoesRound, Stops }

private method(Handle) sampler(card: Card, about: VkSamplerCreateInfo) {
    return Handle(card.device, vkCreateSampler(card.device.code, about), (d, c) => vkDestroySampler(d, c, null));
}

// `isSmooth` : ses pixels se fondent l'un dans l'autre, et elle reste nette vue de biais. Sinon, on les voit.
method(Handle) Card.look(isSmooth: bool, edge: Edge) {
    let slanted = isSmooth && canSmooth && edge == Edge.Repeats;
    let stop = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
    return sampler(this, VkSamplerCreateInfo {
        magFilter: if (isSmooth) VK_FILTER_LINEAR else VK_FILTER_NEAREST, minFilter: VK_FILTER_LINEAR, mipmapMode: VK_SAMPLER_MIPMAP_MODE_LINEAR,
        addressModeU: if (edge == Edge.Stops) stop else VK_SAMPLER_ADDRESS_MODE_REPEAT,
        addressModeV: if (edge == Edge.Repeats) VK_SAMPLER_ADDRESS_MODE_REPEAT else stop, addressModeW: if (edge == Edge.Repeats) VK_SAMPLER_ADDRESS_MODE_REPEAT else stop,
        anisotropyEnable: slanted, maxAnisotropy: if (slanted) 8 else 1, maxLod: 16
    });
}

// Pour les ombres : il compare des distances, et tout est éclairé au-delà du bord.
method(Handle) Card.shadowLook() {
    let out = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_BORDER;
    return sampler(this, VkSamplerCreateInfo {
        magFilter: VK_FILTER_LINEAR, minFilter: VK_FILTER_LINEAR, addressModeU: out, addressModeV: out, addressModeW: out, maxAnisotropy: 1,
        compareEnable: true, compareOp: VK_COMPARE_OP_LESS_OR_EQUAL, borderColor: VK_BORDER_COLOR_FLOAT_OPAQUE_WHITE
    });
}

// --- Ce que reçoit un shader ---

let NUMBERS = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;            // une liste de nombres,
let FRAME = VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER;              // les réglages d'une image,
let LOOK = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;       // une image à regarder,
let WRITE = VK_DESCRIPTOR_TYPE_STORAGE_IMAGE;               // ou une image à remplir

// La forme d'une table : ce qu'elle contient, dans l'ordre de ses « binding », et les étapes qui s'en servent.
method(Handle) Card.form(kinds: int[], stages: int) {
    return Handle(device, vkCreateDescriptorSetLayout(device.code, VkDescriptorSetLayoutCreateInfo {
        pBindings: (0..<kinds.length).map(i => VkDescriptorSetLayoutBinding { binding: i, descriptorType: kinds[i], descriptorCount: 1, stageFlags: stages })
    }), (d, c) => vkDestroyDescriptorSetLayout(d, c, null));
}

// Toutes les tables d'un shader, une par « set », et combien d'octets on donne directement à cette étape ; 0 : aucun.
method(Handle) Card.forms(all: Handle[], stage: int, size: int) { return forms(all, if (size == 0) [] else [VkPushConstantRange { stageFlags: stage, size: size }]); }
method(Handle) Card.forms(all: Handle[], ranges: VkPushConstantRange[]) {
    return Handle(device, vkCreatePipelineLayout(device.code, VkPipelineLayoutCreateInfo { pSetLayouts: all.map(f => f.code), pPushConstantRanges: ranges }),
        (d, c) => vkDestroyPipelineLayout(d, c, null));
}

enum Given { Bytes(kind: int, store: Store), Picture(sheet: Sheet, look: Handle), Depths(sheet: Sheet, look: Handle), Blank(sheet: Sheet) }

// Une table remplie : le shader y trouve chaque chose à son numéro.
class Table {
    private let pool: Handle;
    private let given: Given[];             // gardés aussi longtemps qu'elle
    let code: int;

    constructor(card: Card, form: Handle, given: Given[]) {
        let d = card.device;
        this.given = given;
        let p = Handle(d, vkCreateDescriptorPool(d.code, VkDescriptorPoolCreateInfo {
            maxSets: 1, pPoolSizes: [NUMBERS, FRAME, LOOK, WRITE].map(kind => VkDescriptorPoolSize { type: kind, descriptorCount: given.length })
        }), (d, c) => vkDestroyDescriptorPool(d, c, null));
        pool = p;
        let c = vkAllocateDescriptorSets(d.code, VkDescriptorSetAllocateInfo { descriptorPool: p.code, pSetLayouts: [form.code] })[0];
        code = c;
        let writes: VkWriteDescriptorSet[] = [];
        for (let i, g in given) {
            let w = VkWriteDescriptorSet { dstSet: c, dstBinding: i, descriptorCount: 1 };
            match (g) {
                Bytes(kind, store) => { w.descriptorType = kind; w.pBufferInfo = [VkDescriptorBufferInfo { buffer: store.code, range: VK_WHOLE_SIZE }]; }
                Picture(sheet, look) => { w.descriptorType = LOOK; w.pImageInfo = [VkDescriptorImageInfo { sampler: look.code, imageView: sheet.view, imageLayout: READY }]; }
                Depths(sheet, look) => { w.descriptorType = LOOK; w.pImageInfo = [VkDescriptorImageInfo { sampler: look.code, imageView: sheet.view, imageLayout: KNOWN }]; }
                Blank(sheet) => { w.descriptorType = WRITE; w.pImageInfo = [VkDescriptorImageInfo { imageView: sheet.view, imageLayout: WRITTEN }]; }
            }
            writes.push(w);
        }
        vkUpdateDescriptorSets(d.code, writes, []);
    }
}

// Les rangements d'une image : un calcul y écrit, la carte la regarde, y dessine, y note des distances, les compare et les regarde à la fois, la copie ailleurs, ou
// y copie quelque chose.
let WRITTEN = VK_IMAGE_LAYOUT_GENERAL;
let READY = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
let DRAWN = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
let MEASURED = VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;
let KNOWN = VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL;
let TAKEN = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
let FILLED = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;

// --- Dessiner ---

private method(VkPipelineShaderStageCreateInfo) stage(kind: int, shader: Handle) {
    return VkPipelineShaderStageCreateInfo { stage: kind, module: shader.code, pName: "main" };
}

private method(Handle) finished(card: Card, about: VkGraphicsPipelineCreateInfo) {
    return Handle(card.device, vkCreateGraphicsPipelines(card.device.code, 0, [about])[0], (d, c) => vkDestroyPipeline(d, c, null));
}

// Selon l'opacité de ce que l'on dessine par-dessus.
private method(VkPipelineColorBlendAttachmentState) blend() {
    return VkPipelineColorBlendAttachmentState { blendEnable: true, srcColorBlendFactor: VK_BLEND_FACTOR_SRC_ALPHA, dstColorBlendFactor: VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
        srcAlphaBlendFactor: VK_BLEND_FACTOR_ONE, dstAlphaBlendFactor: VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA, colorWriteMask: 0b1111 };
}

// D'où viennent les coins : d'un modèle, d'un modèle qui a des os, ou de nulle part, si le shader les trouve lui-même.
enum Corners { Model, Bones, Nowhere }

// Une façon de dessiner la scène. Pour les ombres, seules les distances comptent, et les shaders le savent par leur constante 0 ; `fragment` ne sert alors
// qu'à trouver les trous d'une image. `samples` : en combien de points se calcule un pixel de la scène.
method(Handle) Card.drawing(vertex: Handle, fragment: Handle?, forms: Handle, from: Corners, isShadow: bool, samples: int) {
    let place = stage(VK_SHADER_STAGE_VERTEX_BIT, vertex);
    place.pSpecializationInfo = VkSpecializationInfo { pMapEntries: [VkSpecializationMapEntry { constantID: 0, size: 4 }], pData: [if (isShadow) 1 else 0, 0, 0, 0] };
    let stages = [place];
    if (fragment != null) { stages.push(stage(VK_SHADER_STAGE_FRAGMENT_BIT, fragment)); }

    // Un coin après l'autre, une forme après l'autre, et pour un personnage, ses os après chaque coin.
    let four = VK_FORMAT_R32G32B32A32_SFLOAT;
    let bindings = [VkVertexInputBindingDescription { binding: 1, stride: ITEM_SIZE, inputRate: VK_VERTEX_INPUT_RATE_INSTANCE }];
    let fields = (0..<ITEM_SIZE / 16).map(i => VkVertexInputAttributeDescription { location: 3 + i, binding: 1, format: four, offset: i * 16 });
    if (from != Corners.Nowhere) {
        bindings.push(VkVertexInputBindingDescription { binding: 0, stride: CORNER_SIZE });
        fields.pushAll([VkVertexInputAttributeDescription { location: 0, format: VK_FORMAT_R32G32B32_SFLOAT },
            VkVertexInputAttributeDescription { location: 1, format: VK_FORMAT_R32G32B32_SFLOAT, offset: 12 },
            VkVertexInputAttributeDescription { location: 2, format: VK_FORMAT_R32G32_SFLOAT, offset: 24 }]);
    }
    if (from == Corners.Bones) {
        bindings.push(VkVertexInputBindingDescription { binding: 2, stride: BONES_SIZE });
        fields.pushAll([VkVertexInputAttributeDescription { location: 10, binding: 2, format: four }, VkVertexInputAttributeDescription { location: 11, binding: 2, format: four, offset: 16 }]);
    }
    return finished(this, VkGraphicsPipelineCreateInfo {
        pNext: VkPipelineRenderingCreateInfo { pColorAttachmentFormats: if (isShadow) [] else [LIGHTS], depthAttachmentFormat: if (isShadow) SHADOWS else DEPTHS },
        pStages: stages,
        pVertexInputState: VkPipelineVertexInputStateCreateInfo { pVertexBindingDescriptions: bindings, pVertexAttributeDescriptions: fields },
        pInputAssemblyState: VkPipelineInputAssemblyStateCreateInfo { topology: VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST },
        pViewportState: VkPipelineViewportStateCreateInfo { viewportCount: 1, scissorCount: 1 },
        pRasterizationState: VkPipelineRasterizationStateCreateInfo { lineWidth: 1 },
        pMultisampleState: VkPipelineMultisampleStateCreateInfo { rasterizationSamples: if (isShadow) VK_SAMPLE_COUNT_1_BIT else samples },
        // Pour les ombres, 1 est loin ; pour la scène, c'est 0 : les distances y sont plus précises.
        pDepthStencilState: VkPipelineDepthStencilStateCreateInfo { depthTestEnable: true, depthWriteEnable: true,
            depthCompareOp: if (isShadow) VK_COMPARE_OP_LESS else VK_COMPARE_OP_GREATER, maxDepthBounds: 1 },
        pColorBlendState: VkPipelineColorBlendStateCreateInfo { pAttachments: if (isShadow) [] else [blend()] },
        pDynamicState: VkPipelineDynamicStateCreateInfo { pDynamicStates: [VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR, VK_DYNAMIC_STATE_DEPTH_WRITE_ENABLE] },
        layout: forms.code
    });
}

// Une façon de dessiner des particules : chacune est un carré, que le shader place d'après `size` octets. Sa couleur est déjà multipliée par son opacité : elle
// peut ainsi cacher ce qui est derrière, s'y ajouter, ou un peu des deux. Ce qui est devant la cache, mais elle ne cache pas les suivantes.
method(Handle) Card.specks(vertex: Handle, fragment: Handle, forms: Handle, size: int, samples: int) {
    let mixed = blend();
    mixed.srcColorBlendFactor = VK_BLEND_FACTOR_ONE;
    return finished(this, VkGraphicsPipelineCreateInfo {
        pNext: VkPipelineRenderingCreateInfo { pColorAttachmentFormats: [LIGHTS], depthAttachmentFormat: DEPTHS },
        pStages: [stage(VK_SHADER_STAGE_VERTEX_BIT, vertex), stage(VK_SHADER_STAGE_FRAGMENT_BIT, fragment)],
        pVertexInputState: VkPipelineVertexInputStateCreateInfo {
            pVertexBindingDescriptions: [VkVertexInputBindingDescription { stride: size, inputRate: VK_VERTEX_INPUT_RATE_INSTANCE }],
            pVertexAttributeDescriptions: (0..<size / 16).map(i => VkVertexInputAttributeDescription { location: i, format: VK_FORMAT_R32G32B32A32_SFLOAT, offset: i * 16 })
        },
        pInputAssemblyState: VkPipelineInputAssemblyStateCreateInfo { topology: VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP },
        pViewportState: VkPipelineViewportStateCreateInfo { viewportCount: 1, scissorCount: 1 },
        pRasterizationState: VkPipelineRasterizationStateCreateInfo { lineWidth: 1 },
        pMultisampleState: VkPipelineMultisampleStateCreateInfo { rasterizationSamples: samples },
        pDepthStencilState: VkPipelineDepthStencilStateCreateInfo { depthTestEnable: true, depthCompareOp: VK_COMPARE_OP_GREATER, maxDepthBounds: 1 },
        pColorBlendState: VkPipelineColorBlendStateCreateInfo { pAttachments: [mixed] },
        pDynamicState: VkPipelineDynamicStateCreateInfo { pDynamicStates: [VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR] },
        layout: forms.code
    });
}

// Une façon de dessiner à plat, dans des images de ce format. Chaque forme est un rectangle, décrit par `size` octets : quatre nombres après quatre nombres.
method(Handle) Card.flat(vertex: Handle, fragment: Handle, forms: Handle, format: int, size: int) {
    return finished(this, VkGraphicsPipelineCreateInfo {
        pNext: VkPipelineRenderingCreateInfo { pColorAttachmentFormats: [format] },
        pStages: [stage(VK_SHADER_STAGE_VERTEX_BIT, vertex), stage(VK_SHADER_STAGE_FRAGMENT_BIT, fragment)],
        pVertexInputState: VkPipelineVertexInputStateCreateInfo {
            pVertexBindingDescriptions: [VkVertexInputBindingDescription { stride: size, inputRate: VK_VERTEX_INPUT_RATE_INSTANCE }],
            pVertexAttributeDescriptions: (0..<size / 16).map(i => VkVertexInputAttributeDescription { location: i, format: VK_FORMAT_R32G32B32A32_SFLOAT, offset: i * 16 })
        },
        pInputAssemblyState: VkPipelineInputAssemblyStateCreateInfo { topology: VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP },
        pViewportState: VkPipelineViewportStateCreateInfo { viewportCount: 1, scissorCount: 1 },
        pRasterizationState: VkPipelineRasterizationStateCreateInfo { lineWidth: 1 },
        pMultisampleState: VkPipelineMultisampleStateCreateInfo { rasterizationSamples: VK_SAMPLE_COUNT_1_BIT },
        pColorBlendState: VkPipelineColorBlendStateCreateInfo { pAttachments: [blend()] },
        pDynamicState: VkPipelineDynamicStateCreateInfo { pDynamicStates: [VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR] },
        layout: forms.code
    });
}

// Une façon de calculer.
method(Handle) Card.computing(shader: Handle, forms: Handle) {
    let about = VkComputePipelineCreateInfo { stage: stage(VK_SHADER_STAGE_COMPUTE_BIT, shader), layout: forms.code };
    return Handle(device, vkCreateComputePipelines(device.code, 0, [about])[0], (d, c) => vkDestroyPipeline(d, c, null));
}
