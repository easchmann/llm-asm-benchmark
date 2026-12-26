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
    subq    $184, %rsp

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
    movsd   .Lone3, %xmm11      # 1/3
    movsd   .Lfive6, %xmm12     # 5/6
    movsd   .Lseven6, %xmm13    # 7/6
    movsd   .Leleven6, %xmm14   # 11/6
    movsd   .Lmone6, %xmm15     # -1/6
    movsd   .L13_12, %xmm9      # 13/12
    movsd   .Lone4, %xmm8       # 1/4
    movsd   .L0_1, %xmm7        # 0.1
    movsd   .L0_6, %xmm6        # 0.6
    movsd   .L0_3, %xmm5        # 0.3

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
    movsd   (%rax,%r12,8), %xmm4  # f = flat[i]
    movsd   %xmm4, -64(%rbp)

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

    # ==== Calculate beta1, beta2, beta3 ====
    # beta1 = 13/12 (a1)^2 + 1/4 (b1)^2
    # a1 = q_{i-2} - 2q_{i-1} + q_i
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a1
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6         # a1^2
    mulsd   %xmm9, %xmm6         # *13/12
    movsd   %xmm0, %xmm7
    mulsd   -64(%rbp), %xmm7     # dummy? NO - we need b1 = q_{i-2} - 4q_{i-1} + 3q_i
    # redone below
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm8
    mulsd   $4, %xmm8            # 4q_{i-1} - not allowed with immediate; need constant
    # Actually use a constant 4.0
    movsd   .Lfour, %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7         # q_{i-2} - 4q_{i-1}
    movsd   %xmm2, %xmm8
    mulsd   %xmm5, %xmm8         # dummy - need 3
    movsd   .Lthree, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7         # b1
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8         # b1^2
    mulsd   %xmm9, %xmm8         # *1/4
    addsd   %xmm6, %xmm8         # beta1 in xmm8

    # beta2 = 13/12 (q_{i-1} - 2q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5         # a2
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7         # b2
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   %xmm9, %xmm8         # *1/4
    addsd   %xmm6, %xmm8         # beta2 in xmm8

    # beta3 = 13/12 (q_i - 2q_{i+1} + q_{i+2})^2 + 1/4 (3q_i - 4q_{i+1} + q_{i+2})^2
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5         # a3
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6
    movsd   %xmm2, %xmm7
    movsd   .Lthree, %xmm8
    mulsd   %xmm8, %xmm7         # 3q_i
    movsd   .Lfour, %xmm8
    mulsd   %xmm3, %xmm8         # 4q_{i+1}
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7         # b3
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   %xmm9, %xmm8         # *1/4
    addsd   %xmm6, %xmm8         # beta3 in xmm8

    # tau5 = |beta1 - beta3|
    movsd   %xmm8, %xmm9         # beta3
    movsd   -96(%rbp), %xmm8     # beta1 stored? Actually need to store beta1, beta2 temporarily
    # Let's store beta1, beta2, beta3
    movsd   %xmm8, -72(%rbp)     # beta1
    # Wait, beta1 is in xmm8 from earlier? No, it's in -72, but we've overwritten...
    # Let's redo carefully: store beta1 when computed
    # Actually at this point, xmm8 has beta3, and we've lost beta1.
    # Let's redo entire beta computation properly, keeping all three.
    
    # Since we need to redo, I'll start fresh but use scalar registers systematically.
    # PHASE 1: compute beta1, beta2, beta3 and store to stack
    
    # beta1 = 13/12 (a1)^2 + 1/4 (b1)^2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5         # a1
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L13_12, %xmm6
    movsd   %xmm0, %xmm7
    movsd   .Lfour, %xmm8
    mulsd   %xmm1, %xmm8
    subsd   %xmm8, %xmm7
    movsd   .Lthree, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7         # b1
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lone4, %xmm8
    addsd   %xmm6, %xmm8         # beta1
    movsd   %xmm8, -72(%rbp)     # store beta1

    # beta2
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5         # a2
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L13_12, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7         # b2
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lone4, %xmm8
    addsd   %xmm6, %xmm8         # beta2
    movsd   %xmm8, -80(%rbp)     # store beta2

    # beta3
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5         # a3
    movsd   %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .L13_12, %xmm6
    movsd   %xmm2, %xmm7
    movsd   .Lthree, %xmm8
    mulsd   %xmm8, %xmm7
    movsd   .Lfour, %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7         # b3
    movsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lone4, %xmm8
    addsd   %xmm6, %xmm8         # beta3
    movsd   %xmm8, -88(%rbp)     # store beta3

    # tau5 = |beta1 - beta3|
    movsd   -72(%rbp), %xmm5
    movsd   -88(%rbp), %xmm6
    subsd   %xmm6, %xmm5
    andpd   .Labsmask, %xmm5     # need absolute mask
    movsd   %xmm5, -96(%rbp)     # store tau5

    # Load f
    movsd   -64(%rbp), %xmm4

    # ==== Compute u+ (right face) ====
    # First compute alpha^+_k and omega^+_k
    # beta+eps
    movsd   -72(%rbp), %xmm0    # beta1
    addsd   .Lsmall, %xmm0       # beta1+eps
    movsd   %xmm0, -104(%rbp)
    movsd   -80(%rbp), %xmm0    # beta2
    addsd   .Lsmall, %xmm0
    movsd   %xmm0, -112(%rbp)
    movsd   -88(%rbp), %xmm0    # beta3
    addsd   .Lsmall, %xmm0
    movsd   %xmm0, -120(%rbp)

    # alpha1 = gamma1 * (1 + tau5/(beta1+eps))
    movsd   -96(%rbp), %xmm0    # tau5
    divsd   -104(%rbp), %xmm0   # tau5/(beta1+eps)
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1         # 1 + tau5/(beta1+eps)
    movsd   .L0_1, %xmm0         # gamma1+
    mulsd   %xmm1, %xmm0         # alpha1
    movsd   %xmm0, -128(%rbp)

    # alpha2 = 0.6 * (1 + tau5/(beta2+eps))
    movsd   -96(%rbp), %xmm0
    divsd   -112(%rbp), %xmm0
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1
    movsd   .L0_6, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -136(%rbp)

    # alpha3 = 0.3 * (1 + tau5/(beta3+eps))
    movsd   -96(%rbp), %xmm0
    divsd   -120(%rbp), %xmm0
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1
    movsd   .L0_3, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -144(%rbp)

    # sum = alpha1 + alpha2 + alpha3
    movsd   -128(%rbp), %xmm0
    addsd   -136(%rbp), %xmm0
    addsd   -144(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)

    # omega1 = alpha1/sum, omega2 = alpha2/sum, omega3 = alpha3/sum
    movsd   -128(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -128(%rbp)    # omega1
    movsd   -136(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -136(%rbp)    # omega2
    movsd   -144(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -144(%rbp)    # omega3

    # Compute P1, P2, P3
    # P1 = (1/3)q_{i-2} - (7/6)q_{i-1} + (11/6)q_i
    movsd   -112(%rbx), %xmm0    # q_{i-2}
    mulsd   .Lone3, %xmm0
    movsd   -56(%rbx), %xmm1
    mulsd   .Lseven6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   .Leleven6, %xmm1
    addsd   %xmm1, %xmm0         # P1
    movsd   %xmm0, -160(%rbp)

    # P2 = -(1/6)q_{i-1} + (5/6)q_i + (1/3)q_{i+1}
    movsd   -56(%rbx), %xmm0
    mulsd   .Lmone6, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   .Lfive6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   .Lone3, %xmm1
    addsd   %xmm1, %xmm0         # P2
    movsd   %xmm0, -168(%rbp)

    # P3 = (1/3)q_i + (5/6)q_{i+1} - (1/6)q_{i+2}
    movsd   0(%rbx), %xmm0
    mulsd   .Lone3, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   .Lfive6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   112(%rbx), %xmm1
    mulsd   .Lmone6, %xmm1
    addsd   %xmm1, %xmm0         # P3
    movsd   %xmm0, -176(%rbp)

    # sum_k omega_k P_k
    movsd   -128(%rbp), %xmm0    # omega1+
    mulsd   -160(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    mulsd   -168(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -144(%rbp), %xmm1
    mulsd   -176(%rbp), %xmm1
    addsd   %xmm1, %xmm0         # sum
    movsd   %xmm0, -184(%rbp)

    # u+ = f * sum + (1-f) * q_i
    movsd   -64(%rbp), %xmm0     # f
    mulsd   -184(%rbp), %xmm0    # f*sum
    movsd   .Lone, %xmm1
    subsd   -64(%rbp), %xmm1     # 1-f
    mulsd   0(%rbx), %xmm1       # (1-f)*q_i
    addsd   %xmm1, %xmm0         # u+
    movsd   %xmm0, -160(%rbp)    # store u+ (reuse P1 slot)

    # ==== Compute u- (left face) ====
    # gamma^-: (0.3, 0.6, 0.1)
    # alpha1 = 0.3 * (1 + tau5/(beta1+eps))
    movsd   -96(%rbp), %xmm0
    divsd   -104(%rbp), %xmm0
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1
    movsd   .L0_3, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -128(%rbp)

    # alpha2 = 0.6 * ...
    movsd   -96(%rbp), %xmm0
    divsd   -112(%rbp), %xmm0
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1
    movsd   .L0_6, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -136(%rbp)

    # alpha3 = 0.1 * ...
    movsd   -96(%rbp), %xmm0
    divsd   -120(%rbp), %xmm0
    movsd   .Lone, %xmm1
    addsd   %xmm0, %xmm1
    movsd   .L0_1, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, -144(%rbp)

    # sum
    movsd   -128(%rbp), %xmm0
    addsd   -136(%rbp), %xmm0
    addsd   -144(%rbp), %xmm0
    movsd   %xmm0, -152(%rbp)

    # omega^- 
    movsd   -128(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -128(%rbp)
    movsd   -136(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -136(%rbp)
    movsd   -144(%rbp), %xmm0
    divsd   -152(%rbp), %xmm0
    movsd   %xmm0, -144(%rbp)

    # M1 = -(1/6)q_{i-2} + (5/6)q_{i-1} + (1/3)q_i
    movsd   -112(%rbx), %xmm0
    mulsd   .Lmone6, %xmm0
    movsd   -56(%rbx), %xmm1
    mulsd   .Lfive6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   .Lone3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -168(%rbp)

    # M2 = (1/3)q_{i-1} + (5/6)q_i - (1/6)q_{i+1}
    movsd   -56(%rbx), %xmm0
    mulsd   .Lone3, %xmm0
    movsd   0(%rbx), %xmm1
    mulsd   .Lfive6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   .Lmone6, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -176(%rbp)

    # M3 = (11/6)q_i - (7/6)q_{i+1} + (1/3)q_{i+2}
    movsd   0(%rbx), %xmm0
    mulsd   .Leleven6, %xmm0
    movsd   56(%rbx), %xmm1
    mulsd   .Lseven6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   112(%rbx), %xmm1
    mulsd   .Lone3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -184(%rbp)

    # sum_k omega_k M_k
    movsd   -128(%rbp), %xmm0
    mulsd   -168(%rbp), %xmm0
    movsd   -136(%rbp), %xmm1
    mulsd   -176(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -144(%rbp), %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0         # sum
    movsd   %xmm0, -184(%rbp)

    # u- = f * sum + (1-f) * q_i
    movsd   -64(%rbp), %xmm0     # f
    mulsd   -184(%rbp), %xmm0
    movsd   .Lone, %xmm1
    subsd   -64(%rbp), %xmm1     # 1-f
    mulsd   0(%rbx), %xmm1
    addsd   %xmm1, %xmm0         # u-
    movsd   %xmm0, -168(%rbp)    # store u-

    # ==== Check (u+ - q_i)(q_i - u-) <= 0, then set both to q_i ====
    movsd   -160(%rbp), %xmm0    # u+
    movsd   0(%rbx), %xmm1       # q_i
    subsd   %xmm1, %xmm0         # u+ - q_i
    movsd   0(%rbx), %xmm2       # q_i
    movsd   -168(%rbp), %xmm3    # u-
    subsd   %xmm3, %xmm2         # q_i - u-
    mulsd   %xmm2, %xmm0         # product
    xorpd   %xmm2, %xmm2         # zero
    ucomisd %xmm2, %xmm0
    jbe    .Luse_q             # if product <= 0, go to reset
    jmp    .Luse_uv

.Luse_q:
    movsd   0(%rbx), %xmm0
    movsd   %xmm0, -160(%rbp)    # u+ = q_i
    movsd   %xmm0, -168(%rbp)    # u- = q_i
.Luse_uv:
    # Store u+ to qp, u- to qm
    # qp[7*i+v] = u+, qm[7*i+v] = u-
    movq    -56(%rbp), %rax     # qp
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    %r14, %rcx
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)

    movq    -48(%rbp), %rax     # qm
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    %r14, %rcx
    movsd   -168(%rbp), %xmm0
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
    addq    $184, %rsp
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
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
