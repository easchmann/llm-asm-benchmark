.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    mov     rcx, rdi            # rcx = loop counter (n)
    mov     rdi, rdx            # rdi = flat pointer (output)
    # rsi = q (base pointer for cell i, will increment by 56 each iteration)

    # Load constants into XMM registers (xmm8-xmm15)
    movsd   xmm8,  [rel const_1e_99]
    movsd   xmm9,  [rel const_0_85]
    movsd   xmm10, [rel const_0_10]
    movsd   xmm11, [rel const_0_75]
    movsd   xmm12, [rel const_0_50]
    movsd   xmm13, [rel const_1_0]
    movsd   xmm14, [rel const_0_0]
    movq    xmm15, [rel abs_mask]      # 0x7FFFFFFFFFFFFFFF in low 64 bits

    test    rcx, rcx
    jz      .done

.loop:
    # Load primitive values for cell i (base pointer in rsi)
    # Offsets in bytes from base_i = q + 56*i
    movsd   xmm0, [rsi + 32]     # p[i-2]
    movsd   xmm1, [rsi + 88]     # p[i-1]
    movsd   xmm2, [rsi + 144]    # p[i]
    movsd   xmm3, [rsi + 200]    # p[i+1]
    movsd   xmm4, [rsi + 256]    # p[i+2]
    movsd   xmm5, [rsi + 120]    # u[i]
    movsd   xmm6, [rsi + 176]    # u[i+1]
    movsd   xmm7, [rsi + 152]    # gamma[i]

    # d1 = |p[i+1] - p[i-1]|
    subsd   xmm3, xmm1           # xmm3 = p[i+1] - p[i-1]
    andpd   xmm3, xmm15          # xmm3 = d1 (absolute value)

    # d2 = |p[i+2] - p[i-2]|
    subsd   xmm4, xmm0           # xmm4 = p[i+2] - p[i-2]
    andpd   xmm4, xmm15          # xmm4 = d2

    # Save d1 for later z computation
    movsd   xmm0, xmm3           # xmm0 = d1

    # b = d1 / max(d2, 1e-99)
    maxsd   xmm4, xmm8           # xmm4 = max(d2, 1e-99)
    divsd   xmm3, xmm4           # xmm3 = b

    # z = d1 / (gamma[i] * p[i])
    mulsd   xmm7, xmm2           # xmm7 = gamma[i] * p[i]
    divsd   xmm0, xmm7           # xmm0 = z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   xmm1, xmm9           # xmm1 = 0.85
    subsd   xmm1, xmm3           # xmm1 = 0.85 - b
    divsd   xmm1, xmm10          # xmm1 = (0.85 - b) / 0.10
    minsd   xmm1, xmm13          # xmm1 = min(1, ...)
    maxsd   xmm1, xmm14          # xmm1 = a

    # f = 1 (default)
    movsd   xmm4, xmm13          # xmm4 = 1.0

    # if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z) / 0.50))
    comisd  xmm6, xmm5           # compare u[i+1] and u[i]
    jae     .skip_alt            # jump if u[i+1] >= u[i]

    movsd   xmm2, xmm11          # xmm2 = 0.75
    subsd   xmm2, xmm0           # xmm2 = 0.75 - z
    divsd   xmm2, xmm12          # xmm2 = (0.75 - z) / 0.50
    minsd   xmm2, xmm13          # xmm2 = min(1, ...)
    maxsd   xmm2, xmm1           # xmm2 = max(a, ...) = f_alt
    movsd   xmm4, xmm2           # f = f_alt

.skip_alt:
    # flat[i] = min(1, f)
    minsd   xmm4, xmm13
    movsd   [rdi], xmm4          # store result

    # Advance to next cell
    add     rsi, 56              # next base_i (7 doubles * 8 bytes)
    add     rdi, 8               # next flat element
    dec     rcx
    jnz     .loop

.done:
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 8
const_1e_99: .double 1e-99
const_0_85:  .double 0.85
const_0_10:  .double 0.10
const_0_75:  .double 0.75
const_0_50:  .double 0.50
const_1_0:   .double 1.0
const_0_0:   .double 0.0
abs_mask:    .quad  0x7FFFFFFFFFFFFFFF
