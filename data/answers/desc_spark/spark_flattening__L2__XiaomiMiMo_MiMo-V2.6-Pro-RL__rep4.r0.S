        .macro  FLATTEN_F
        vmovsd  -24(%r8), %xmm1         # p_{j-1}
        vmovsd   88(%r8), %xmm2         # p_{j+1}
        vsubsd  %xmm1, %xmm2, %xmm2     # p_{j+1} - p_{j-1}
        vandpd  %xmm15, %xmm2, %xmm2    # Delta p_j = |p_{j+1} - p_{j-1}|
        vmovsd  -80(%r8), %xmm3         # p_{j-2}
        vmovsd  144(%r8), %xmm4         # p_{j+2}
        vsubsd  %xmm3, %xmm4, %xmm4     # p_{j+2} - p_{j-2}
        vandpd  %xmm15, %xmm4, %xmm4    # |p_{j+2} - p_{j-2}|
        vmaxsd  %xmm10, %xmm4, %xmm4    # max(eta, |p_{j+2} - p_{j-2}|)
        vdivsd  %xmm4, %xmm2, %xmm5     # b_j
        vmovsd   32(%r8), %xmm1         # p_j
        vmovsd   40(%r8), %xmm3         # gamma_j
        vmulsd  %xmm3, %xmm1, %xmm6     # gamma_j * p_j
        vdivsd  %xmm6, %xmm2, %xmm6     # Z_j = Delta p_j / (gamma_j p_j)
        vsubsd  %xmm5, %xmm13, %xmm1    # 0.85 - b_j
        vdivsd  %xmm11, %xmm1, %xmm1    # (0.85-b_j)/(0.85-0.75)
        vminsd  %xmm12, %xmm1, %xmm1    # min(1, ...)
        vxorpd  %xmm0, %xmm0, %xmm0     # 0.0
        vmaxsd  %xmm0, %xmm1, %xmm1     # a_j = max(0, min(1, ...))
        vsubsd  %xmm6, %xmm14, %xmm2    # 0.75 - Z_j
        vaddsd  %xmm2, %xmm2, %xmm2     # (0.75-Z_j)/(0.75-0.25)   ( /0.5 == *2 )
        vminsd  %xmm12, %xmm2, %xmm2    # min(1, ...)
        vmaxsd  %xmm2, %xmm1, %xmm1     # max(a_j, min(1, ...))
        vmovsd  -48(%r8), %xmm0         # u_{j-1}
        vmovsd   64(%r8), %xmm3         # u_{j+1}
        vcmpltsd %xmm0, %xmm3, %xmm5    # mask = (u_{j+1} < u_{j-1}) ? ~0 : 0
        vandpd  %xmm5, %xmm1, %xmm1     # candidate when true
        vandnpd %xmm12, %xmm5, %xmm2    # 1.0 when false
        vorpd   %xmm2, %xmm1, %xmm9     # f_j
        addq    $56, %r8                # next cell
        .endm

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi                              # n <= 0 -> nothing to do
        jle     .L_ret

        vmovsd  .LC_1(%rip), %xmm12                     # xmm12 = 1.0
        vmovsd  .LC_085(%rip), %xmm13                   # xmm13 = 0.85
        vmovsd  .LC_075(%rip), %xmm14                   # xmm14 = 0.75
        vmovsd  .LC_eta(%rip), %xmm10                   # xmm10 = 1e-99
        vmovups .LC_abs(%rip), %xmm15                   # xmm15 = abs mask
        vsubsd  %xmm14, %xmm13, %xmm11                  # xmm11 = 0.85 - 0.75

        leaq    112(%rsi), %r8                          # r8 = &cell -1
        FLATTEN_F                                       # xmm9 = f_{-1}
        vmovapd %xmm9, %xmm7                            # f_{j-2} slot
        FLATTEN_F                                       # xmm9 = f_0
        vmovapd %xmm9, %xmm8                            # f_{j-1} slot

        movq    %rdi, %rcx                              # rcx = output count
        .p2align 4
.L_loop:
        FLATTEN_F                                       # xmm9 = f_j , j = 1..n
        vminsd  %xmm8, %xmm7, %xmm7                     # min(f_{j-2}, f_{j-1})
        vminsd  %xmm9, %xmm7, %xmm7                     # min3 = min(f_{i-1}, f_i, f_{i+1})
        vmovsd  %xmm7, (%rdx)                           # flat[j-1] = min3
        addq    $8, %rdx
        vmovapd %xmm8, %xmm7                            # shift window
        vmovapd %xmm9, %xmm8
        decq    %rcx
        jnz     .L_loop

.L_ret:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 4
.LC_1:    .double 1.0
.LC_085:  .double 0.85
.LC_075:  .double 0.75
.LC_eta:  .double 1e-99
.LC_abs:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
