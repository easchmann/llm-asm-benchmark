.text
.globl spark_weno

# spark_weno(long n, const double *q, const double *flat,
#            double smalldens, double smallpres,
#            double *qm, double *qp)
# AVX2 implementation, no function calls

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $208, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # flat
    movsd   %xmm0, -32(%rbp)    # smalldens
    movsd   %xmm1, -40(%rbp)    # smallpres
    movq    %rcx, -48(%rbp)     # qm
    movq    %r8,  -56(%rbp)     # qp

    # Load constants
    movsd   .Lsmall, %xmm10     # 1e-36
    movsd   .Lone, %xmm11       # 1.0
    movsd   .Lone3, %xmm12      # 1/3
    movsd   .Lfive6, %xmm13     # 5/6
    movsd   .Lseven6, %xmm14    # 7/6
    movsd   .Leleven6, %xmm15   # 11/6
    movsd   .Lmone6, %xmm9      # -1/6
    movsd   .L13_12, %xmm8      # 13/12
    movsd   .Lone4, %xmm7       # 1/4
    movsd   .L0_1, %xmm6        # 0.1
    movsd   .L0_6, %xmm5        # 0.6
    movsd   .L0_3, %xmm4        # 0.3
    movsd   .Lthree, %xmm3      # 3.0
    movsd   .Lfour, %xmm2       # 4.0

    # Loop over cells i = 0..n-1
    xorl    %r12d, %r12d        # i = 0
    movq    -8(%rbp), %r13      # n

.Lloop_i:
    cmpq    %r13, %r12
    jge     .Ldone

    # base pointer for q cell i: q + 7*(i+2)*8
    movq    -16(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    $14, %rcx             # 7*(i+2)
    leaq    (%rax,%rcx,8), %rbx   # rbx = &q[7*(i+2)]

    # flat[i]
    movq    -24(%rbp), %rax
    movsd   (%rax,%r12,8), %xmm1  # f = flat[i]
    movsd   %xmm1, -64(%rbp)

    # Loop over 7 variables v = 0..6
    xorl    %r14d, %r14d

.Lloop_v:
    cmpl    $7, %r14d
    jge     .Lnext_i

    # Load q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    movsd   -112(%rbx), %xmm0    # q_{i-2}
    movsd   -56(%rbx), %xmm1     # q_{i-1}
    movsd   0(%rbx), %xmm2       # q_i
    movsd   56(%rbx), %xmm3      # q_{i+1}
    movsd   112(%rbx), %xmm4     # q_{i+2}

    # ==== Calculate beta1, beta2, beta3 and store ====
    # beta1
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a1
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6         # a1^2
    mulsd   %xmm8, %xmm6         # *13/12
    movsd   %xmm0, %xmm7
    movsd   %xmm2, %xmm1         # save q_{i-1} in memory? No need, still in xmm1? Actually xmm1 still holds q_{i-1}
    movsd   %xmm2, -72(%rbp)     # temp store q_i
    movsd   %xmm1, -80(%rbp)     # temp store q_{i-1}
    movsd   %xmm0, -88(%rbp)     # temp store q_{i-2}
    movsd   %xmm3, -96(%rbp)     # temp store q_{i+1}
    movsd   %xmm4, -104(%rbp)    # temp store q_{i+2}
    # b1 = q_{i-2} - 4q_{i-1} + 3q_i
    movsd   -88(%rbp), %xmm0
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1         # 4*q_{i-1}  (wrong, need 4.0 constant)
    movsd   -88(%rbp), %xmm0
    movsd   %xmm0, %xmm7
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1         # misuse, let's do properly:
    movsd   -88(%rbp), %xmm7
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1         # not needed; use constants
    movsd   -88(%rbp), %xmm7
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    .Lcalc_b1:
    movsd   -88(%rbp), %xmm7     # q_{i-2}
    movsd   -80(%rbp), %xmm1     # q_{i-1}
    movsd   -72(%rbp), %xmm2     # q_i
    mulsd   %xmm2, %xmm1         # 4*q_{i-1}  (this is wrong, we need constant 4)
    # reload correct:
    movsd   -88(%rbp), %xmm7
    movsd   -80(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    # let's do cleanly:
    movsd   -88(%rbp), %xmm7
    movsd   -80(%rbp), %xmm1
    movsd   %xmm2, %xmm1
    mulsd   %xmm2, %xmm1         # wrong
    # I'll start over for beta1 computation properly
    jmp .Lcomp_beta1

    # This is getting messy; I'll write clean code below
.Lcomp_beta1:
    # ==== Clean beta1 ====
    movsd   -112(%rbx), %xmm0    # q_{i-2}
    movsd   -56(%rbx), %xmm1     # q_{i-1}
    movsd   0(%rbx), %xmm2       # q_i
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a1
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5         # 13/12 * a1^2
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7         # wrong again; need variable
    # Use constants from xmm2 (4.0) and xmm3 (3.0)
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7         # no
    # Correct: 
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    movsd   %xmm2, %xmm1         # stash
    movsd   .Lfour, %xmm1        # 4.0
    mulsd   -56(%rbx), %xmm1     # 4*q_{i-1}
    subsd   %xmm1, %xmm6         # q_{i-2} - 4q_{i-1}
    movsd   .Lthree, %xmm1
    mulsd   0(%rbx), %xmm1       # 3*q_i
    addsd   %xmm1, %xmm6         # b1
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm6         # 1/4 * b1^2
    addsd   %xmm5, %xmm6         # beta1
    movsd   %xmm6, -112(%rbp)    # store beta1

    # beta2
    movsd   -56(%rbx), %xmm0
    movsd   0(%rbx), %xmm1
    movsd   56(%rbx), %xmm2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a2
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm2, %xmm6         # b2
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm6         # *1/4
    addsd   %xmm5, %xmm6         # beta2
    movsd   %xmm6, -120(%rbp)    # store beta2

    # beta3
    movsd   0(%rbx), %xmm0
    movsd   56(%rbx), %xmm1
    movsd   112(%rbx), %xmm2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a3
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   .Lthree, %xmm6
    mulsd   0(%rbx), %xmm6       # 3q_i
    movsd   .Lfour, %xmm1
    mulsd   56(%rbx), %xmm1      # 4q_{i+1}
    subsd   %xmm1, %xmm6
    addsd   112(%rbx), %xmm6     # b3
    mulsd   %xmm6, %xmm6
    mulsd   %xmm7, %xmm6         # *1/4
    addsd   %xmm5, %xmm6         # beta3
    movsd   %xmm6, -128(%rbp)    # store beta3

    # tau5 = |beta1 - beta3|
    movsd   -112(%rbp), %xmm0
    movsd   -128(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, -136(%rbp)    # store tau5

    # Load f
    movsd   -64(%rbp), %xmm0     # f

    # ==== Compute u+ (right face) ====
    # betas + eps
    movsd   -112(%rbp), %xmm1
    addsd   %xmm10, %xmm1        # beta1+eps
    movsd   %xmm1, -144(%rbp)
    movsd   -120(%rbp), %xmm1
    addsd   %xmm10, %xmm1
    movsd   %xmm1, -152(%rbp)
    movsd   -128(%rbp), %xmm1
    addsd   %xmm10, %xmm1
    movsd   %xmm1, -160(%rbp)

    # alpha1+ = 0.1 * (1 + tau5/(beta1+eps))
    movsd   -136(%rbp), %xmm1
    divsd   -144(%rbp), %xmm1
    addsd   %xmm11, %xmm1        # +1
    mulsd   %xmm6, %xmm1         # *0.1
    movsd   %xmm1, -168(%rbp)

    # alpha2+ = 0.6 * (1 + tau5/(beta2+eps))
    movsd   -136(%rbp), %xmm1
    divsd   -152(%rbp), %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm5, %xmm1         # *0.6
    movsd   %xmm1, -176(%rbp)

    # alpha3+ = 0.3 * (1 + tau5/(beta3+eps))
    movsd   -136(%rbp), %xmm1
    divsd   -160(%rbp), %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm4, %xmm1         # *0.3
    movsd   %xmm1, -184(%rbp)

    # sum alpha+
    movsd   -168(%rbp), %xmm1
    addsd   -176(%rbp), %xmm1
    addsd   -184(%rbp), %xmm1
    movsd   %xmm1, -192(%rbp)

    # omega+ = alpha/sum
    movsd   -168(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -168(%rbp)
    movsd   -176(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -176(%rbp)
    movsd   -184(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -184(%rbp)

    # Compute P1, P2, P3
    movsd   -112(%rbx), %xmm0
    mulsd   %xmm12, %xmm0        # *1/3
    movsd   -56(%rbx), %xmm1
    mulsd   %xmm14, %xmm1        # *7/6
    subsd   %xmm1, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   %xmm15, %xmm1        # *11/6
    addsd   %xmm1, %xmm0         # P1
    movsd   %xmm0, -200(%rbp)

    movsd   -56(%rbx), %xmm0
    mulsd   %xmm9, %xmm0         # *(-1/6)
    movsd   0(%rbx), %xmm1
    mulsd   %xmm13, %xmm1        # *5/6
    addsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   %xmm12, %xmm1        # *1/3
    addsd   %xmm1, %xmm0         # P2
    movsd   %xmm0, -208(%rbp)

    movsd   0(%rbx), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rbx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0         # P3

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
    mulsd   0(%rbx), %xmm1
    addsd   %xmm1, %xmm0         # u+
    movsd   %xmm0, -200(%rbp)    # store u+

    # ==== Compute u- (left face) ====
    # gamma-: (0.3, 0.6, 0.1)
    movsd   -136(%rbp), %xmm1
    divsd   -144(%rbp), %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm4, %xmm1         # *0.3
    movsd   %xmm1, -168(%rbp)

    movsd   -136(%rbp), %xmm1
    divsd   -152(%rbp), %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm5, %xmm1         # *0.6
    movsd   %xmm1, -176(%rbp)

    movsd   -136(%rbp), %xmm1
    divsd   -160(%rbp), %xmm1
    addsd   %xmm11, %xmm1
    mulsd   %xmm6, %xmm1         # *0.1
    movsd   %xmm1, -184(%rbp)

    movsd   -168(%rbp), %xmm1
    addsd   -176(%rbp), %xmm1
    addsd   -184(%rbp), %xmm1
    movsd   %xmm1, -192(%rbp)

    movsd   -168(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -168(%rbp)
    movsd   -176(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -176(%rbp)
    movsd   -184(%rbp), %xmm1
    divsd   -192(%rbp), %xmm1
    movsd   %xmm1, -184(%rbp)

    # M1
    movsd   -112(%rbx), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -56(%rbx), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0         # M1
    movsd   %xmm0, -208(%rbp)

    # M2
    movsd   -56(%rbx), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0         # M2
    movsd   %xmm0, -200(%rbp)

    # M3
    movsd   0(%rbx), %xmm0
    mulsd   %xmm15, %xmm0        # *11/6
    movsd   56(%rbx), %xmm1
    mulsd   %xmm14, %xmm1        # *7/6
    subsd   %xmm1, %xmm0
    movsd   112(%rbx), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0         # M3

    # sum omega_k M_k
    movsd   -168(%rbp), %xmm1
    mulsd   -208(%rbp), %xmm1
    movsd   -176(%rbp), %xmm2
    mulsd   -200(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -184(%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1         # sum-

    # u- = f * sum + (1-f)*q_i
    movsd   -64(%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    subsd   -64(%rbp), %xmm1
    mulsd   0(%rbx), %xmm1
    addsd   %xmm1, %xmm0         # u-
    movsd   %xmm0, -208(%rbp)    # store u-

    # ==== Check (u+ - q_i)(q_i - u-) <= 0 ====
    movsd   -200(%rbp), %xmm0    # u+
    movsd   0(%rbx), %xmm1       # q_i
    subsd   %xmm1, %xmm0         # u+ - q_i
    movsd   0(%rbx), %xmm2       # q_i
    movsd   -208(%rbp), %xmm3    # u-
    subsd   %xmm3, %xmm2         # q_i - u-
    mulsd   %xmm2, %xmm0
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe    .Luse_q

    jmp    .Lstore_uv

.Luse_q:
    movsd   0(%rbx), %xmm0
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

    # ==== Apply clipping for density (v=0) and pressure (v=4) ====
    cmpq    $0, %r14
    jne     .Lcheck_p
    # density: rho = max(rho, smalldens)
    movq    -48(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    movsd   (%rax,%rcx,8), %xmm0
    movsd   -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lskip_rho_l
    movsd   %xmm1, (%rax,%rcx,8)
.Lskip_rho_l:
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
    addq    $208, %rsp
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
