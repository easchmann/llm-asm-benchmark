.section .rodata
.align 8
const_1e_99: .double 1e-99
const_10:    .double 10.0
const_8_5:   .double 8.5
const_2:     .double 2.0
const_1_5:   .double 1.5
const_1_0:   .double 1.0
const_0_0:   .double 0.0
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    mov     r10, rdi            # save n
    test    r10, r10
    jle     .Lend
    xor     rcx, rcx            # i = 0

.Lloop_i:
    vmovsd  xmm0, [rip + const_1_0]   # m = 1.0
    lea     r9, [rsi + rcx*56]        # base = q + 56*i

    # j = i-1
    lea     r8, [r9 + 112]            # cell_ptr = q + 56*(i+2)
    INNER_LOOP

    # j = i
    lea     r8, [r9 + 168]            # cell_ptr = q + 56*(i+3)
    INNER_LOOP

    # j = i+1
    lea     r8, [r9 + 224]            # cell_ptr = q + 56*(i+4)
    INNER_LOOP

    vmovsd  [rdx + rcx*8], xmm0       # flat[i] = m
    inc     rcx
    cmp     rcx, r10
    jl      .Lloop_i

.Lend:
    ret

.macro INNER_LOOP
    # d1 = |p[j+1] - p[j-1]|
    vmovsd  xmm1, [r8 + 88]           # p_jp1
    vmovsd  xmm2, [r8 - 24]           # p_jm1
    vsubsd  xmm1, xmm1, xmm2
    vandpd  xmm1, xmm1, [rip + abs_mask]
    vmovsd  xmm4, xmm1                # d1

    # d2 = |p[j+2] - p[j-2]|
    vmovsd  xmm2, [r8 + 144]          # p_jp2
    vmovsd  xmm3, [r8 - 80]           # p_jm2
    vsubsd  xmm2, xmm2, xmm3
    vandpd  xmm2, xmm2, [rip + abs_mask]  # d2

    # beta = d1 / max(d2, 1e-99)
    vmaxsd  xmm2, xmm2, [rip + const_1e_99]
    vdivsd  xmm1, xmm4, xmm2          # beta

    # z = d1 / (gamma[j] * p[j])
    vmovsd  xmm2, [r8 + 40]           # gamma_j
    vmovsd  xmm3, [r8 + 32]           # p_j
    vmulsd  xmm2, xmm2, xmm3          # gamma_j * p_j
    vdivsd  xmm4, xmm4, xmm2          # z

    # f = max(0, min(1, 8.5 - 10*beta))
    vmulsd  xmm1, xmm1, [rip + const_10]
    vmovsd  xmm5, [rip + const_8_5]
    vsubsd  xmm5, xmm5, xmm1
    vmaxsd  xmm5, xmm5, [rip + const_0_0]
    vminsd  xmm5, xmm5, [rip + const_1_0]   # f

    # f2 = min(1, 1.5 - 2*z)
    vmulsd  xmm2, xmm4, [rip + const_2]
    vmovsd  xmm3, [rip + const_1_5]
    vsubsd  xmm3, xmm3, xmm2
    vminsd  xmm3, xmm3, [rip + const_1_0]   # f2

    # f_cond = max(f, f2)
    vmaxsd  xmm4, xmm5, xmm3

    # condition: u[j+1] < u[j-1]
    vmovsd  xmm2, [r8 + 64]           # u_jp1
    vmovsd  xmm3, [r8 - 48]           # u_jm1
    vcmpsd  xmm2, xmm2, xmm3, 1       # mask = (u_jp1 < u_jm1)

    # f_new = blend(1.0, f_cond, mask)
    vmovsd  xmm3, [rip + const_1_0]   # 1.0
    vblendvpd xmm5, xmm3, xmm4, xmm2

    # m = min(m, f)
    vminsd  xmm0, xmm0, xmm5
.endm

.size spark_flattening, .-spark_flattening
