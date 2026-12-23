.section .rodata
.align 16
const_0_85:  .double 0.85
const_0_10:  .double 0.10
const_0_75:  .double 0.75
const_0_50:  .double 0.50
const_1_0:   .double 1.0
const_1e_99: .double 1e-99
const_0_0:   .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    mov     rcx, rdi            # n (volatile)
    mov     r10, rsi            # q
    add     r10, 112            # q + 56*2 = address of cell 0
    mov     r11, rdx            # flat

    # Load constants into XMM registers
    vmovsd  xmm8,  [const_0_85]
    vmovsd  xmm9,  [const_0_10]
    vmovsd  xmm10, [const_0_75]
    vmovsd  xmm11, [const_0_50]
    vmovsd  xmm12, [const_1_0]
    vmovsd  xmm13, [const_1e_99]
    vmovsd  xmm14, [const_0_0]

    test    rcx, rcx
    jz      .Lend               # n >= 1 per spec, but safe

.Lloop:
    # Load all required values for cell i (r10 points to cell i)
    vmovsd  xmm0, [r10 - 80]    # p_im2   (cell i-2 pressure)
    vmovsd  xmm1, [r10 - 24]    # p_im1   (cell i-1 pressure)
    vmovsd  xmm2, [r10 + 32]    # p_i     (cell i pressure)
    vmovsd  xmm3, [r10 + 88]    # p_ip1   (cell i+1 pressure)
    vmovsd  xmm4, [r10 + 144]   # p_ip2   (cell i+2 pressure)
    vmovsd  xmm5, [r10 + 8]     # vx_i    (cell i x-velocity)
    vmovsd  xmm6, [r10 + 64]    # vx_ip1  (cell i+1 x-velocity)
    vmovsd  xmm7, [r10 + 40]    # gamma_i (cell i adiabatic index)

    # d = |p_ip1 - p_im1|
    vsubsd  xmm1, xmm3, xmm1
    vabsd   xmm1, xmm1

    # denom_b = |p_ip2 - p_im2|
    vsubsd  xmm0, xmm4, xmm0
    vabsd   xmm0, xmm0

    # denom_b = max(denom_b, 1e-99)
    vmaxsd  xmm0, xmm0, xmm13

    # b = d / denom_b
    vdivsd  xmm1, xmm1, xmm0

    # z = d / (gamma_i * p_i)
    vmulsd  xmm0, xmm7, xmm2
    vdivsd  xmm0, xmm1, xmm0    # z in xmm0, b preserved in xmm1

    # if (vx_ip1 < vx_i) compute flattening, else flat[i] = 1
    vcomisd xmm6, xmm5
    jae     .Lelse

    # val1 = (0.85 - b) / 0.10
    vsubsd  xmm2, xmm8, xmm1
    vdivsd  xmm2, xmm2, xmm9
    # clamp val1 to [0, 1]
    vminsd  xmm2, xmm2, xmm12
    vmaxsd  xmm2, xmm2, xmm14

    # val2 = (0.75 - z) / 0.50
    vsubsd  xmm3, xmm10, xmm0
    vdivsd  xmm3, xmm3, xmm11
    # cap val2 at 1
    vminsd  xmm3, xmm3, xmm12

    # flat = max(val1, val2)
    vmaxsd  xmm2, xmm2, xmm3
    # flat = min(flat, 1)
    vminsd  xmm2, xmm2, xmm12

    vmovsd  [r11], xmm2
    jmp     .Lnext

.Lelse:
    vmovsd  [r11], xmm12        # flat[i] = 1.0

.Lnext:
    add     r10, 56             # advance to next cell
    add     r11, 8              # advance flat pointer
    dec     rcx
    jnz     .Lloop

.Lend:
    ret
.size ni_flattening, .-ni_flattening
