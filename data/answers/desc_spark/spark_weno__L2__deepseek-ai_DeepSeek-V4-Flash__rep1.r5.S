.text
.globl spark_weno

# spark_weno(long n, const double *q, const double *flat,
#            double smalldens, double smallpres,
#            double *qm, double *qp)
# System V calling convention:
# rdi = n, rsi = q, rdx = flat
# xmm0 = smalldens, xmm1 = smallpres
# rcx = qm, r8 = qp

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $256, %rsp

    # Save all arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # flat
    movsd   %xmm0, -32(%rbp)    # smalldens
    movsd   %xmm1, -40(%rbp)    # smallpres
    movq    %rcx, -48(%rbp)     # qm
    movq    %r8,  -56(%rbp)     # qp

    # Load constants into xmm registers
    movsd   .Lsmall(%rip), %xmm10     # 1e-36
    movsd   .Lone(%rip), %xmm11       # 1.0
    movsd   .Lone3(%rip), %xmm12      # 1/3
    movsd   .Lfive6(%rip), %xmm13     # 5/6
    movsd   .Lseven6(%rip), %xmm14    # 7/6
    movsd   .Leleven6(%rip), %xmm15   # 11/6
    movsd   .Lmone6(%rip), %xmm9      # -1/6
    movsd   .L13_12(%rip), %xmm8      # 13/12
    movsd   .Lone4(%rip), %xmm7       # 1/4
    movsd   .L0_1(%rip), %xmm6        # 0.1
    movsd   .L0_6(%rip), %xmm5        # 0.6
    movsd   .L0_3(%rip), %xmm4        # 0.3
    movsd   .Lthree(%rip), %xmm3      # 3.0
    movsd   .Lfour(%rip), %xmm2       # 4.0

    # Loop over cells i = 0..n-1
    xorl    %r12d, %r12d        # i = 0
    movq    -8(%rbp), %r13      # n

.Lloop_i:
    cmpq    %r13, %r12
    jge     .Ldone

    # Base pointer for q cell i: q + 7*(i+2)*8
    movq    -16(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    $14, %rcx             # 7*(i+2)
    leaq    (%rax,%rcx,8), %rbx   # rbx = &q[7*(i+2)]

    # Load flat[i]
    movq    -24(%rbp), %rax
    movsd   (%rax,%r12,8), %xmm1  # f = flat[i]
    movsd   %xmm1, -64(%rbp)

    # Loop over 7 variables v = 0..6
    xorl    %r14d, %r14d

.Lloop_v:
    cmpl    $7, %r14d
    jge     .Lnext_i

    # Load the 5 relevant cell values (same variable v)
    movsd   -112(%rbx), %xmm0    # q_{i-2}
    movsd   -56(%rbx), %xmm1     # q_{i-1}
    movsd   0(%rbx), %xmm2       # q_i
    movsd   56(%rbx), %xmm3      # q_{i+1}
    movsd   112(%rbx), %xmm4     # q_{i+2}

    # Save the 5 values to stack for reuse
    movsd   %xmm0, -72(%rbp)     # q_{i-2}
    movsd   %xmm1, -80(%rbp)     # q_{i-1}
    movsd   %xmm2, -88(%rbp)     # q_i
    movsd   %xmm3, -96(%rbp)     # q_{i+1}
    movsd   %xmm4, -104(%rbp)    # q_{i+2}

    # === beta1 ===
    # a1 = q_{i-2} - 2*q_{i-1} + q_i
    movsd   -72(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm1, %xmm0
    addsd   -88(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm8, %xmm0         # 13/12 * a1^2
    movsd   %xmm0, -112(%rbp)    # part1

    # b1 = q_{i-2} - 4*q_{i-1} + 3*q_i
    movsd   -72(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1         # 4*q_{i-1}  (xmm2 = 4.0)
    subsd   %xmm1, %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm3, %xmm1         # 3*q_i  (xmm3 = 3.0)
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm7, %xmm0         # 1/4 * b1^2
    addsd   -112(%rbp), %xmm0    # beta1
    movsd   %xmm0, -112(%rbp)    # save beta1

    # === beta2 ===
    # a2 = q_{i-1} - 2*q_i + q_{i+1}
    movsd   -80(%rbp), %xmm0
    movsd   -88(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm1, %xmm0
    addsd   -96(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm8, %xmm0         # 13/12 * a2^2
    movsd   %xmm0, -120(%rbp)    # part2

    # b2 = q_{i-1} - q_{i+1}
    movsd   -80(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm7, %xmm0         # 1/4 * b2^2
    addsd   -120(%rbp), %xmm0    # beta2
    movsd   %xmm0, -120(%rbp)    # save beta2

    # === beta3 ===
    # a3 = q_i - 2*q_{i+1} + q_{i+2}
    movsd   -88(%rbp), %xmm0
    movsd   -96(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    subsd   %xmm1, %xmm0
    addsd   -104(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm8, %xmm0         # 13/12 * a3^2
    movsd   %xmm0, -128(%rbp)    # part3

    # b3 = 3*q_i - 4*q_{i+1} + q_{i+2}
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm3, %xmm0         # 3*q_i  (xmm3 = 3.0)
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm2, %xmm1         # 4*q_{i+1}  (xmm2 = 4.0)
    subsd   %xmm1, %xmm0
    addsd   -104(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   %xmm7, %xmm0         # 1/4 * b3^2
    addsd   -128(%rbp), %xmm0    # beta3
    movsd   %xmm0, -128(%rbp)    # save beta3

    # tau5 = |beta1 - beta3|
    movsd   -112(%rbp), %xmm0
    movsd   -128(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, -136(%rbp)    # save tau5

    # === Compute u+ (right face) ===
    # eps for betas
    movsd   -112(%rbp), %xmm0
    addsd   %xmm10, %xmm0        # beta1+eps
    movsd   %xmm0, -144(%rbp)
    movsd   -120(%rbp), %xmm0
    addsd   %xmm10, %xmm0        # beta2+eps
    movsd   %xmm0, -152(%rbp)
    movsd   -128(%rbp), %xmm0
    addsd   %xmm10, %xmm0        # beta3+eps
    movsd   %xmm0, -160(%rbp)

    # gamma+ = (0.1, 0.6, 0.3)
    movsd   -136(%rbp), %xmm0
    divsd   -144(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm6, %xmm0         # *0.1
    movsd   %xmm0, -168(%rbp)    # alpha1+

    movsd   -136(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm5, %xmm0         # *0.6
    movsd   %xmm0, -176(%rbp)    # alpha2+

    movsd   -136(%rbp), %xmm0
    divsd   -160(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm4, %xmm0         # *0.3
    movsd   %xmm0, -184(%rbp)    # alpha3+

    # sum alpha+
    movsd   -168(%rbp), %xmm0
    addsd   -176(%rbp), %xmm0
    addsd   -184(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)    # sum+

    # omega+ = alpha/sum
    movsd   -168(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -168(%rbp)    # omega1+
    movsd   -176(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -176(%rbp)    # omega2+
    movsd   -184(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -184(%rbp)    # omega3+

    # Compute P1, P2, P3
    # P1 = (1/3)q_{i-2} - (7/6)q_{i-1} + (11/6)q_i
    movsd   -72(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -200(%rbp)    # P1

    # P2 = -(1/6)q_{i-1} + (5/6)q_i + (1/3)q_{i+1}
    movsd   -80(%rbp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -208(%rbp)    # P2

    # P3 = (1/3)q_i + (5/6)q_{i+1} - (1/6)q_{i+2}
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    # xmm0 = P3

    # sum omega_k P_k
    movsd   -168(%rbp), %xmm1
    mulsd   -200(%rbp), %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   -208(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1         # sum+

    # u+ = f * sum + (1-f)*q_i
    movsd   -64(%rbp), %xmm0     # f
    mulsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    subsd   -64(%rbp), %xmm1     # 1-f
    mulsd   -88(%rbp), %xmm1     # * q_i
    addsd   %xmm1, %xmm0         # u+
    movsd   %xmm0, -200(%rbp)    # save u+

    # === Compute u- (left face) ===
    # gamma- = (0.3, 0.6, 0.1)
    movsd   -136(%rbp), %xmm0
    divsd   -144(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm4, %xmm0         # *0.3
    movsd   %xmm0, -168(%rbp)    # alpha1-

    movsd   -136(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm5, %xmm0         # *0.6
    movsd   %xmm0, -176(%rbp)    # alpha2-

    movsd   -136(%rbp), %xmm0
    divsd   -160(%rbp), %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm6, %xmm0         # *0.1
    movsd   %xmm0, -184(%rbp)    # alpha3-

    # sum alpha-
    movsd   -168(%rbp), %xmm0
    addsd   -176(%rbp), %xmm0
    addsd   -184(%rbp), %xmm0
    movsd   %xmm0, -192(%rbp)    # sum-

    # omega- = alpha/sum
    movsd   -168(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -168(%rbp)    # omega1-
    movsd   -176(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -176(%rbp)    # omega2-
    movsd   -184(%rbp), %xmm0
    divsd   -192(%rbp), %xmm0
    movsd   %xmm0, -184(%rbp)    # omega3-

    # M1 = -(1/6)q_{i-2} + (5/6)q_{i-1} + (1/3)q_i
    movsd   -72(%rbp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -208(%rbp)    # M1

    # M2 = (1/3)q_{i-1} + (5/6)q_i - (1/6)q_{i+1}
    movsd   -80(%rbp), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   -88(%rbp), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -216(%rbp)    # M2

    # M3 = (11/6)q_i - (7/6)q_{i+1} + (1/3)q_{i+2}
    movsd   -88(%rbp), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   -96(%rbp), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -104(%rbp), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    # xmm0 = M3

    # sum omega_k M_k
    movsd   -168(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   -216(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1         # sum-

    # u- = f * sum + (1-f)*q_i
    movsd   -64(%rbp), %xmm0     # f
    mulsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    subsd   -64(%rbp), %xmm1     # 1-f
    mulsd   -88(%rbp), %xmm1     # * q_i
    addsd   %xmm1, %xmm0         # u-
    movsd   %xmm0, -208(%rbp)    # save u-

    # === Check (u+ - q_i)(q_i - u-) <= 0 ===
    movsd   -200(%rbp), %xmm0    # u+
    movsd   -88(%rbp), %xmm1     # q_i
    subsd   %xmm1, %xmm0         # u+ - q_i
    movsd   -88(%rbp), %xmm2     # q_i
    movsd   -208(%rbp), %xmm3    # u-
    subsd   %xmm3, %xmm2         # q_i - u-
    mulsd   %xmm2, %xmm0         # product
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe    .Luse_q

    jmp    .Lstore_uv

.Luse_q:
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, -200(%rbp)    # u+ = q_i
    movsd   %xmm0, -208(%rbp)    # u- = q_i

.Lstore_uv:
    # Store u+ to qp, u- to qm
    movq    -56(%rbp), %rax      # qp
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    %r14, %rcx
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)

    movq    -48(%rbp), %rax      # qm
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    %r14, %rcx
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)

    # === Apply clipping for density (v=0) and pressure (v=4) ===
    cmpq    $0, %r14
    jne     .Lcheck_p
    # density: rho = max(rho, smalldens)
    # For qm
    movq    -48(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    movsd   (%rax,%rcx,8), %xmm0
    movsd   -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_rho_l
    movsd   %xmm1, (%rax,%rcx,8)
.Lskip_rho_l:
    # For qp
    movq    -56(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    movsd   (%rax,%rcx,8), %xmm0
    movsd   -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_rho_r
    movsd   %xmm1, (%rax,%rcx,8)
.Lskip_rho_r:
    jmp     .Lend_clip

.Lcheck_p:
    cmpq    $4, %r14
    jne     .Lend_clip
    # pressure: p = max(p, smallpres)
    # For qm
    movq    -48(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    $4, %rcx
    movsd   (%rax,%rcx,8), %xmm0
    movsd   -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_p_l
    movsd   %xmm1, (%rax,%rcx,8)
.Lskip_p_l:
    # For qp
    movq    -56(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    $4, %rcx
    movsd   (%rax,%rcx,8), %xmm0
    movsd   -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_p_r
    movsd   %xmm1, (%rax,%rcx,8)
.Lskip_p_r:
.Lend_clip:

    # advance variable index
    incl    %r14d
    jmp     .Lloop_v

.Lnext_i:
    # advance cells
    incq    %r12
    jmp     .Lloop_i

.Ldone:
    # restore and return
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.Lsmall:    .double 1e-36
.Lone:      .double 1.0
.Lone3:     .double 0.33333333333333333333
.Lfive6:    .double 0.83333333333333333333
.Lseven6:   .double 1.16666666666666666667
.Leleven6:  .double 1.83333333333333333333
.Lmone6:    .double -0.16666666666666666667
.L13_12:    .double 1.08333333333333333333
.Lone4:     .double 0.25
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.L0_1:      .double 0.1
.L0_6:      .double 0.6
.L0_3:      .double 0.3
.Labsmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
