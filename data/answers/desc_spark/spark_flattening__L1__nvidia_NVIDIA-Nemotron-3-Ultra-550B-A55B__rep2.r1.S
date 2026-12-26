.section .rodata
.align 16
const_1e_99: .double 1e-99
const_10:    .double 10.0
const_8_5:   .double 8.5
const_2:     .double 2.0
const_1_5:   .double 1.5
const_1_0:   .double 1.0
const_0_0:   .double 0.0
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.macro INNER_LOOP base_reg
    # base_reg (r8) points to start of cell j (7 doubles)
    # d1 = |p[j+1] - p[j-1]|
    # p offset = 4*8 = 32. Cell stride = 56.
    # p[j+1] at base_reg + 56 + 32 = base_reg + 88
    # p[j-1] at base_reg - 56 + 32 = base_reg - 24
    vmovsd  xmm1, [\base_reg + 88]      # p_jp1
    vmovsd  xmm2, [\base_reg - 24]      # p_jm1
    vsubsd  xmm1, xmm1, xmm2
    vandpd  xmm1, xmm1, [rip + abs_mask] # |p_jp1 - p_jm1|
    vmovsd  xmm4, xmm1                  # d1 (keep in xmm4)

    # d2 = |p[j+2] - p[j-2]|
    # p[j+2] at base_reg + 112 + 32 = base_reg + 144
    # p[j-2] at base_reg - 112 + 32 = base_reg - 80
    vmovsd  xmm2, [\base_reg + 144]     # p_jp2
    vmovsd  xmm3, [\base_reg - 80]      # p_jm2
    vsubsd  xmm2, xmm2, xmm3
    vandpd  xmm2, xmm2, [rip + abs_mask] # d2

    # beta = d1 / max(d2, 1e-99)
    vmaxsd  xmm2, xmm2, [rip + const_1e_99]
    vdivsd  xmm1, xmm4, xmm2            # beta in xmm1

    # z = d1 / (gamma[j] * p[j])
    # gamma offset 5*8=40, p offset 32
    vmovsd  xmm2, [\base_reg + 40]      # gamma_j
    vmovsd  xmm3, [\base_reg + 32]      # p_j
    vmulsd  xmm2, xmm2, xmm3            # gamma_j * p_j
    vdivsd  xmm4, xmm4, xmm2            # z in xmm4 (overwrite d1)

    # f = max(0, min(1, 8.5 - 10*beta))
    vmulsd  xmm1, xmm1, [rip + const_10]  # 10*beta
    vmovsd  xmm5, [rip + const_8_5]       # 8.5
    vsubsd  xmm5, xmm5, xmm1              # 8.5 - 10*beta
    vmaxsd  xmm5, xmm5, [rip + const_0_0] # max(0, ...)
    vminsd  xmm5, xmm5, [rip + const_1_0] # f = min(1, ...) in xmm5

    # f2 = min(1, 1.5 - 2*z)
    vmulsd  xmm2, xmm4, [rip + const_2]   # 2*z
    vmovsd  xmm3, [rip + const_1_5]       # 1.5
    vsubsd  xmm3, xmm3, xmm2              # 1.5 - 2*z
    vminsd  xmm3, xmm3, [rip + const_1_0] # f2 = min(1, ...) in xmm3

    # f_cond = max(f, f2)
    vmaxsd  xmm4, xmm5, xmm3              # f_cond in xmm4

    # condition: u[j+1] < u[j-1]
    # u (x-vel) offset 1*8=8
    # u[j+1] at base_reg + 56 + 8 = base_reg + 64
    # u[j-1] at base_reg - 56 + 8 = base_reg - 48
    vmovsd  xmm2, [\base_reg + 64]        # u_jp1
    vmovsd  xmm3, [\base_reg - 48]        # u_jm1
    vcmpsd  xmm2, xmm2, xmm3, 1           # mask = (u_jp1 < u_jm1) in xmm2

    # f_new = blend(1.0, f_cond, mask)
    # AT&T: vblendvpd mask, src2(true), src1(false), dest
    vmovsd  xmm3, [rip + const_1_0]       # 1.0 (false)
    vblendvpd xmm2, xmm4, xmm3, xmm5      # xmm5 = f_new

    # m = min(m, f_new)
    vminsd  xmm0, xmm0, xmm5
.endm

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    mov     r10, rdi            # n
    test    r10, r10
    jle     .Lend

    # r9 = base pointer for cell i (q + 56*(i+3))
    # i=0 -> q + 168
    lea     r9, [rsi + 168]
    xor     rcx, rcx            # i = 0

.Lloop_i:
    vmovsd  xmm0, [rip + const_1_0]   # m = 1.0

    # j = i-1  (cell i-1 at r9 - 56)
    lea     r8, [r9 - 56]
    INNER_LOOP r8

    # j = i    (cell i at r9)
    mov     r8, r9
    INNER_LOOP r8

    # j = i+1  (cell i+1 at r9 + 56)
    lea     r8, [r9 + 56]
    INNER_LOOP r8

    vmovsd  [rdx + rcx*8], xmm0       # flat[i] = m

    add     r9, 56                    # advance base to next cell (i+1)
    inc     rcx
    cmp     rcx, r10
    jl      .Lloop_i

.Lend:
    ret

.size spark_flattening, .-spark_flattening
