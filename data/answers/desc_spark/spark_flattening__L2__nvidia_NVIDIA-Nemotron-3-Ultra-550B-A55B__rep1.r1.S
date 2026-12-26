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
    vmovsd 256(\basereg), %xmm4       # p_{j+1}
    vmovsd 144(\basereg), %xmm5       # p_{j-1}
    vsubsd %xmm5, %xmm4, %xmm4        # Delta_p = p_{j+1} - p_{j-1}
    vandpd %xmm15, %xmm4, %xmm4       # Delta_p = |Delta_p|

    vmovsd 312(\basereg), %xmm5       # p_{j+2}
    vmovsd 88(\basereg), %xmm6        # p_{j-2}
    vsubsd %xmm6, %xmm5, %xmm5        # p_{j+2} - p_{j-2}
    vandpd %xmm15, %xmm5, %xmm5       # |p_{j+2} - p_{j-2}|
    vmaxsd %xmm8, %xmm5, %xmm5        # denom_b = max(eta, |p_{j+2} - p_{j-2}|)

    vdivsd %xmm5, %xmm4, %xmm7        # b = Delta_p / denom_b

    vmovsd 208(\basereg), %xmm5       # gamma_j
    vmovsd 200(\basereg), %xmm6       # p_j
    vmulsd %xmm6, %xmm5, %xmm5        # gamma_j * p_j
    vdivsd %xmm5, %xmm4, %xmm6        # Z = Delta_p / (gamma_j * p_j)

    vsubsd %xmm7, %xmm9, %xmm5        # 0.85 - b
    vdivsd %xmm11, %xmm5, %xmm5       # (0.85 - b) / 0.1
    vmaxsd %xmm14, %xmm5, %xmm5       # max(0, ...)
    vminisd %xmm13, %xmm5, %xmm5      # min(1, ...) -> a

    vmovsd 232(\basereg), %xmm7       # u_{j+1}
    vmovsd 120(\basereg), %xmm4       # u_{j-1}
    vucomisd %xmm4, %xmm7             # compare u_{j+1} - u_{j-1}
    jb .L_u_less_\@                   # if u_{j+1} < u_{j-1} (CF=1)
    vmovsd %xmm13, \outreg            # f = 1
    jmp .L_done_\@
.L_u_less_\@:
    vsubsd %xmm6, %xmm10, %xmm7       # 0.75 - Z
    vdivsd %xmm12, %xmm7, %xmm7       # (0.75 - Z) / 0.5
    vmaxsd %xmm14, %xmm7, %xmm7       # max(0, ...)
    vminisd %xmm13, %xmm7, %xmm7      # min(1, ...)
    vmaxsd %xmm7, %xmm5, \outreg      # f = max(a, ...)
.L_done_\@:
.endm

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq %rdi, %r10                # save n

    # load constants into xmm8-xmm15
    vmovsd const_eta(%rip), %xmm8
    vmovsd const_0_85(%rip), %xmm9
    vmovsd const_0_75(%rip), %xmm10
    vmovsd const_0_1(%rip), %xmm11
    vmovsd const_0_5(%rip), %xmm12
    vmovsd const_1(%rip), %xmm13
    vmovsd const_0(%rip), %xmm14
    vmovdqa const_abs_mask(%rip), %xmm15

    # r9 = q + 56*j, start with j = -1
    leaq -56(%rsi), %r9
    COMPUTE_F %r9, %xmm2          # f_{-1}
    addq $56, %r9                  # j = 0
    COMPUTE_F %r9, %xmm1          # f_0
    addq $56, %r9                  # j = 1
    COMPUTE_F %r9, %xmm0          # f_1

    # flat[0] = min(f_{-1}, f_0, f_1)
    vminisd %xmm1, %xmm2, %xmm3
    vminisd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx)

    cmpq $1, %r10
    je .L_return

    leaq 8(%rdx), %r8           # pointer to flat[1]
    movq $2, %rcx                  # j = 2
.L_loop:
    addq $56, %r9                  # advance to next j
    COMPUTE_F %r9, %xmm3          # f_j
    vminisd %xmm0, %xmm1, %xmm4
    vminisd %xmm3, %xmm4, %xmm4    # flat[j-1] = min(f_{j-2}, f_{j-1}, f_j)
    vmovsd %xmm4, (%r8)

    # shift f_{j-2}, f_{j-1}, f_j
    vmovsd %xmm1, %xmm2
    vmovsd %xmm0, %xmm1
    vmovsd %xmm3, %xmm0

    addq $8, %r8
    incq %rcx
    cmpq %r10, %rcx
    jle .L_loop

.L_return:
    ret

.size spark_flattening, .-spark_flattening
