.section .rodata
.align 16
const_eta:        .double 1e-99
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_5:        .double 0.5
const_1:          .double 1.0
const_0:          .double 0.0
const_abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function

.macro COMPUTE_F basereg outreg
    vmovsd xmm4, [\basereg + 256]       # p_{j+1}
    vmovsd xmm5, [\basereg + 144]       # p_{j-1}
    vsubsd xmm4, xmm4, xmm5
    vandpd xmm4, xmm4, xmm15            # Delta_p = |p_{j+1} - p_{j-1}|

    vmovsd xmm5, [\basereg + 312]       # p_{j+2}
    vmovsd xmm6, [\basereg + 88]        # p_{j-2}
    vsubsd xmm5, xmm5, xmm6
    vandpd xmm5, xmm5, xmm15
    vmaxsd xmm5, xmm5, xmm8             # denom_b = max(eta, |p_{j+2} - p_{j-2}|)

    vdivsd xmm7, xmm4, xmm5             # b = Delta_p / denom_b

    vmovsd xmm5, [\basereg + 208]       # gamma_j
    vmovsd xmm6, [\basereg + 200]       # p_j
    vmulsd xmm5, xmm5, xmm6             # gamma_j * p_j
    vdivsd xmm6, xmm4, xmm5             # Z = Delta_p / (gamma_j * p_j)

    vsubsd xmm5, xmm9, xmm7             # 0.85 - b
    vdivsd xmm5, xmm5, xmm11            # (0.85 - b) / 0.1
    vmaxsd xmm5, xmm5, xmm14            # max(0, ...)
    vminisd xmm5, xmm5, xmm13           # min(1, ...) -> a

    vmovsd xmm7, [\basereg + 232]       # u_{j+1}
    vmovsd xmm4, [\basereg + 120]       # u_{j-1}
    vucomisd xmm7, xmm4
    jb .L_u_less_\@
    vmovsd \outreg, xmm13               # f = 1
    jmp .L_done_\@
.L_u_less_\@:
    vsubsd xmm7, xmm10, xmm6            # 0.75 - Z
    vdivsd xmm7, xmm7, xmm12            # (0.75 - Z) / 0.5
    vmaxsd xmm7, xmm7, xmm14            # max(0, ...)
    vminisd xmm7, xmm7, xmm13           # min(1, ...)
    vmaxsd \outreg, xmm5, xmm7          # f = max(a, ...)
.L_done_\@:
.endm

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    mov r10, rdi                # save n

    # load constants into xmm8-xmm15
    vmovsd xmm8,  [rel const_eta]
    vmovsd xmm9,  [rel const_0_85]
    vmovsd xmm10, [rel const_0_75]
    vmovsd xmm11, [rel const_0_1]
    vmovsd xmm12, [rel const_0_5]
    vmovsd xmm13, [rel const_1]
    vmovsd xmm14, [rel const_0]
    vmovdqa xmm15, [rel const_abs_mask]

    # r9 = q + 56*j, start with j = -1
    lea r9, [rsi - 56]
    COMPUTE_F r9, xmm2          # f_{-1}
    add r9, 56                  # j = 0
    COMPUTE_F r9, xmm1          # f_0
    add r9, 56                  # j = 1
    COMPUTE_F r9, xmm0          # f_1

    # flat[0] = min(f_{-1}, f_0, f_1)
    vminisd xmm3, xmm2, xmm1
    vminisd xmm3, xmm3, xmm0
    vmovsd [rdx], xmm3

    cmp r10, 1
    je .L_return

    lea r8, [rdx + 8]           # pointer to flat[1]
    mov rcx, 2                  # j = 2
.L_loop:
    add r9, 56                  # advance to next j
    COMPUTE_F r9, xmm3          # f_j
    vminisd xmm4, xmm1, xmm0
    vminisd xmm4, xmm4, xmm3    # flat[j-1] = min(f_{j-2}, f_{j-1}, f_j)
    vmovsd [r8], xmm4

    # shift f_{j-2}, f_{j-1}, f_j
    vmovsd xmm2, xmm1
    vmovsd xmm1, xmm0
    vmovsd xmm0, xmm3

    add r8, 8
    inc rcx
    cmp rcx, r10
    jle .L_loop

.L_return:
    ret

.size spark_flattening, .-spark_flattening
