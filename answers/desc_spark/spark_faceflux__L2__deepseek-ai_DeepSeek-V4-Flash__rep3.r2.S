.globl spark_faceflux
.text

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp

    /* Save arguments */
    movq %rdi, -8(%rbp)      /* n */
    movq %rsi, -16(%rbp)     /* q */
    movq %rdx, -24(%rbp)     /* shock */
    movl %ecx, -28(%rbp)     /* hybrid */
    movsd %xmm0, -40(%rbp)   /* tiny */
    movsd %xmm1, -48(%rbp)   /* smalldens */
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)   /* smallpres */
    movsd 24(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)   /* cvisc */
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     /* flux */

    /* Compute workspace sizes */
    movq -8(%rbp), %rax
    addq $3, %rax
    shlq $3, %rax            /* flatten size = (n+3)*8 */
    movq %rax, -80(%rbp)
    movq %rax, %rcx
    imulq $7, %rcx           /* Q size = (n+3)*7*8 */
    movq %rcx, -88(%rbp)

    /* Allocate workspace on stack */
    movq -80(%rbp), %rax
    movq -88(%rbp), %rcx
    leaq (%rax,%rcx,2), %rax
    subq %rax, %rsp
    movq %rsp, %rbx          /* rbx = flatten base */
    addq -80(%rbp), %rbx
    movq %rbx, %r12          /* r12 = Qplus base */
    addq -88(%rbp), %rbx
    movq %rbx, %r13          /* r13 = Qminus base */

    /* ============ Step 1: flattening ============ */
    /* flatten[C+1] for C=-1..n, so indices 0..n+1 */
    movq -8(%rbp), %rcx
    addq $3, %rcx
    xorl %r14d, %r14d        /* idx = C+1 */
.Lflatten_loop:
    movq %r14, %r15
    subq $1, %r15            /* C = idx-1 */

    /* compute f~ for j = C-1, C, C+1 */
    /* --- j = C-1 --- */
    movq %r15, %rax
    subq $1, %rax            /* j */
    leaq -2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movq -16(%rbp), %rsi
    movsd (%rsi,%rcx,8), %xmm0   /* p_{j-2} */
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm1   /* p_{j-1} */
    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm2   /* p_{j+1} */
    leaq 2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm3   /* p_{j+2} */
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm4   /* p_j */
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $5, %rcx
    movsd (%rsi,%rcx,8), %xmm5   /* gamma_j */

    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    andpd .Labsmask(%rip), %xmm6 /* delta_p_j */
    movsd %xmm3, %xmm7
    subsd %xmm0, %xmm7
    andpd .Labsmask(%rip), %xmm7
    movsd .Leta(%rip), %xmm8
    maxsd %xmm8, %xmm7          /* max(eta, |p_{j+2}-p_{j-2}|) */
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9          /* b_j */
    mulsd %xmm5, %xmm4
    movsd %xmm6, %xmm10
    divsd %xmm4, %xmm10         /* Z_j */

    movsd .Lp85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .Lp10(%rip), %xmm12
    divsd %xmm12, %xmm11
    maxsd .Lzero(%rip), %xmm11
    minsd .Lone(%rip), %xmm11   /* a_j */

    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm13 /* u_{j+1} */
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm14 /* u_{j-1} */
    ucomisd %xmm14, %xmm13
    jae .Lft_skip1
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    movsd .Lp50(%rip), %xmm16
    divsd %xmm16, %xmm15
    maxsd %xmm11, %xmm15
    minsd .Lone(%rip), %xmm15
    jmp .Lft_done1
.Lft_skip1:
    movsd .Lone(%rip), %xmm15
.Lft_done1:
    movsd %xmm15, -96(%rbp)   /* f~_{C-1} */

    /* --- j = C --- */
    movq %r15, %rax
    leaq -2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm0
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm1
    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm2
    leaq 2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm3
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm4
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $5, %rcx
    movsd (%rsi,%rcx,8), %xmm5

    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    andpd .Labsmask(%rip), %xmm6
    movsd %xmm3, %xmm7
    subsd %xmm0, %xmm7
    andpd .Labsmask(%rip), %xmm7
    movsd .Leta(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    mulsd %xmm5, %xmm4
    movsd %xmm6, %xmm10
    divsd %xmm4, %xmm10

    movsd .Lp85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .Lp10(%rip), %xmm12
    divsd %xmm12, %xmm11
    maxsd .Lzero(%rip), %xmm11
    minsd .Lone(%rip), %xmm11

    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm13
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm14
    ucomisd %xmm14, %xmm13
    jae .Lft_skip2
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    movsd .Lp50(%rip), %xmm16
    divsd %xmm16, %xmm15
    maxsd %xmm11, %xmm15
    minsd .Lone(%rip), %xmm15
    jmp .Lft_done2
.Lft_skip2:
    movsd .Lone(%rip), %xmm15
.Lft_done2:
    movsd %xmm15, -104(%rbp)

    /* --- j = C+1 --- */
    movq %r15, %rax
    addq $1, %rax
    leaq -2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm0
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm1
    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm2
    leaq 2(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm3
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rsi,%rcx,8), %xmm4
    leaq 0(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $5, %rcx
    movsd (%rsi,%rcx,8), %xmm5

    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    andpd .Labsmask(%rip), %xmm6
    movsd %xmm3, %xmm7
    subsd %xmm0, %xmm7
    andpd .Labsmask(%rip), %xmm7
    movsd .Leta(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movsd %xmm6, %xmm9
    divsd %xmm7, %xmm9
    mulsd %xmm5, %xmm4
    movsd %xmm6, %xmm10
    divsd %xmm4, %xmm10

    movsd .Lp85(%rip), %xmm11
    subsd %xmm9, %xmm11
    movsd .Lp10(%rip), %xmm12
    divsd %xmm12, %xmm11
    maxsd .Lzero(%rip), %xmm11
    minsd .Lone(%rip), %xmm11

    leaq 1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm13
    leaq -1(%rax), %rcx
    addq $4, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rsi,%rcx,8), %xmm14
    ucomisd %xmm14, %xmm13
    jae .Lft_skip3
    movsd .Lp75(%rip), %xmm15
    subsd %xmm10, %xmm15
    movsd .Lp50(%rip), %xmm16
    divsd %xmm16, %xmm15
    maxsd %xmm11, %xmm15
    minsd .Lone(%rip), %xmm15
    jmp .Lft_done3
.Lft_skip3:
    movsd .Lone(%rip), %xmm15
.Lft_done3:

    /* f_C = min(f~1, f~2, f~3) */
    movsd -96(%rbp), %xmm0
    minsd -104(%rbp), %xmm0
    minsd %xmm15, %xmm0
    movq %rsp, %rdx
    movsd %xmm0, (%rdx,%r14,8)

    incq %r14
    cmpq %rcx, %r14
    jl .Lflatten_loop

    /* ============ Step 2: reconstruction ============ */
    movq -8(%rbp), %rcx
    addq $2, %rcx            /* n+2 iterations (C=-1..n) */
    xorl %r14d, %r14d        /* r14 = C+1 */

.Lrecon_loop:
    movq %r14, %r15
    subq $1, %r15            /* C = r14-1 */

    movq %rsp, %rax
    movsd (%rax,%r14,8), %xmm13   /* f_C */

    xorl %ebx, %ebx          /* var index */
.Lvar_loop:
    /* Load qm2, qm1, q0, q1, q2 for variable %ebx */
    movq -16(%rbp), %rsi

    /* q_{-2} at cell C-2 */
    leaq -2(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm0

    /* q_{-1} at cell C-1 */
    leaq -1(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm1

    /* q_0 at cell C */
    leaq 0(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm2

    /* q_1 at cell C+1 */
    leaq 1(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm3

    /* q_2 at cell C+2 */
    leaq 2(%r15), %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rbx, %rax
    movsd (%rsi,%rax,8), %xmm4

    /* Save original q values */
    movsd %xmm0, -112(%rbp)
    movsd %xmm1, -120(%rbp)
    movsd %xmm2, -128(%rbp)
    movsd %xmm3, -136(%rbp)
    movsd %xmm4, -144(%rbp)

    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm5, %xmm0
    movsd .Lseven6th(%rip), %xmm6
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd .Leleven6th(%rip), %xmm7
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm8        /* P1 */

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*q1 */
    movsd .Lone6th(%rip), %xmm5
    mulsd %xmm5, %xmm1
    xorpd %xmm0, %xmm0
    subsd %xmm1, %xmm0
    movsd .Lfive6th(%rip), %xmm5
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm0
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm9        /* P2 */

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm5, %xmm2
    movsd %xmm2, %xmm0
    movsd .Lfive6th(%rip), %xmm5
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm0
    movsd .Lone6th(%rip), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm0
    movsd %xmm0, %xmm10       /* P3 */

    /* Reload q values */
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    movsd -136(%rbp), %xmm3
    movsd -144(%rbp), %xmm4

    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd .Lone6th(%rip), %xmm5
    mulsd %xmm5, %xmm0
    xorpd %xmm0, %xmm0
    subsd %xmm0, %xmm0
    /* Better: */
    movsd -112(%rbp), %xmm0
    mulsd .Lone6th(%rip), %xmm0
    movsd .Lfive6th(%rip), %xmm5
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd .Lonethird(%rip), %xmm5
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm11       /* M1 */

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*q1 */
    movsd -120(%rbp), %xmm0
    mulsd .Lonethird(%rip), %xmm0
    movsd -128(%rbp), %xmm1
    mulsd .Lfive6th(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm2
    mulsd .Lone6th(%rip), %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm12       /* M2 */

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd -128(%rbp), %xmm0
    mulsd .Leleven6th(%rip), %xmm0
    movsd -136(%rbp), %xmm1
    mulsd .Lseven6th(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd -144(%rbp), %xmm2
    mulsd .Lonethird(%rip), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, %xmm14       /* M3 */

    /* beta1 */
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    movsd %xmm1, %xmm5
    mulsd .Ltwo(%rip), %xmm5
    subsd %xmm5, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lthirteen12(%rip), %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm0, %xmm3
    movsd -112(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    movsd .Lfour(%rip), %xmm5
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd .Lthree(%rip), %xmm5
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm6        /* beta1 */

    /* beta2 */
    movsd -120(%rbp), %xmm0
    movsd -128(%rbp), %xmm1
    movsd -136(%rbp), %xmm2
    movsd %xmm1, %xmm5
    mulsd .Ltwo(%rip), %xmm5
    subsd %xmm5, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lthirteen12(%rip), %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm0, %xmm3
    movsd -120(%rbp), %xmm0
    movsd -136(%rbp), %xmm2
    subsd %xmm2, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm7        /* beta2 */

    /* beta3 */
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd %xmm1, %xmm5
    mulsd .Ltwo(%rip), %xmm5
    subsd %xmm5, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lthirteen12(%rip), %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm0, %xmm3
    movsd -128(%rbp), %xmm0
    movsd -136(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd .Lthree(%rip), %xmm5
    mulsd %xmm5, %xmm0
    movsd .Lfour(%rip), %xmm5
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .Lquarter(%rip), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm3, %xmm0
    movsd %xmm0, %xmm8        /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd %xmm6, %xmm9
    subsd %xmm8, %xmm9
    andpd .Labsmask(%rip), %xmm9

    /* Plus weights (g+=0.1,0.6,0.3) */
    movsd %xmm6, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -152(%rbp)
    movsd %xmm7, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -160(%rbp)
    movsd %xmm8, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -168(%rbp)

    movsd -152(%rbp), %xmm0
    addsd -160(%rbp), %xmm0
    addsd -168(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -152(%rbp)
    movsd -160(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)
    movsd -168(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -168(%rbp)

    /* q+ = f*sum + (1-f)*q0 */
    movsd -152(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    movsd -128(%rbp), %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movq %r12, %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    /* Minus weights (g-=0.3,0.6,0.1) */
    movsd %xmm6, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp3(%rip), %xmm1
    movsd %xmm1, -176(%rbp)
    movsd %xmm7, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp2(%rip), %xmm1
    movsd %xmm1, -184(%rbp)
    movsd %xmm8, %xmm0
    addsd .Leps(%rip), %xmm0
    movsd %xmm9, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    mulsd .Lp1(%rip), %xmm1
    movsd %xmm1, -192(%rbp)

    movsd -176(%rbp), %xmm0
    addsd -184(%rbp), %xmm0
    addsd -192(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -176(%rbp)
    movsd -184(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -184(%rbp)
    movsd -192(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -192(%rbp)

    /* q- = f*sum + (1-f)*q0 */
    movsd -176(%rbp), %xmm0
    mulsd %xmm11, %xmm0
    movsd -184(%rbp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rbp), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm13, %xmm0
    movsd -128(%rbp), %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm13, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movq %r13, %rax
    movq %r14, %rcx
    imulq $7, %rcx
    addq %rbx, %rcx
    movsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    cmpq $7, %rbx
    jl .Lvar_loop

    incq %r14
    cmpq %rcx, %r14
    jl .Lrecon_loop

    /* ============ Step 3: face loop ============ */
    xorl %r14d, %r14d        /* face index f */
.Lface_loop:
    movq -8(%rbp), %rax
    cmpq %rax, %r14
    jge .Lface_done

    /* A = f-1, B = f */
    movq %r14, %r15
    subq $1, %r15            /* A */

    /* Load V_L = Qplus_A (7 doubles) */
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax
    movq %r12, %rdx
    leaq (%rdx,%rax,8), %rdx
    movsd (%rdx), %xmm0       /* rhoL */
    movsd 8(%rdx), %xmm1      /* uL */
    movsd 16(%rdx), %xmm2     /* vL */
    movsd 24(%rdx), %xmm3     /* wL */
    movsd 32(%rdx), %xmm4     /* pL */
    movsd 40(%rdx), %xmm5     /* gammaL */
    movsd 48(%rdx), %xmm6     /* epsL */

    /* Load V_R = Qminus_B (7 doubles) */
    movq %r14, %rax
    addq $1, %rax
    imulq $7, %rax
    movq %r13, %rsi
    leaq (%rsi,%rax,8), %rsi
    movsd (%rsi), %xmm7       /* rhoR */
    movsd 8(%rsi), %xmm8      /* uR */
    movsd 16(%rsi), %xmm9     /* vR */
    movsd 24(%rsi), %xmm10    /* wR */
    movsd 32(%rsi), %xmm11    /* pR */
    movsd 40(%rsi), %xmm12    /* gammaR */
    movsd 48(%rsi), %xmm13    /* epsR */

    /* Clamp densities and pressures */
    movsd -48(%rbp), %xmm14   /* smalldens */
    maxsd %xmm14, %xmm0
    maxsd %xmm14, %xmm7
    movsd -56(%rbp), %xmm14   /* smallpres */
    maxsd %xmm14, %xmm4
    maxsd %xmm14, %xmm11

    /* H = (shock_A != 0) or (shock_B != 0) */
    movq -24(%rbp), %rsi
    movq %r15, %rax
    addq $1, %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jne .Lshock_true
    movq %r14, %rax
    addq $1, %rax
    movq (%rsi,%rax,8), %rax
    testq %rax, %rax
    jne .Lshock_true
    xorl %ecx, %ecx
    jmp .Lshock_done
.Lshock_true:
    movl $1, %ecx
.Lshock_done:
    movl %ecx, -200(%rbp)    /* H as int */

    /* Check tiny condition */
    movsd -40(%rbp), %xmm14   /* tiny */
    movsd %xmm0, %xmm15
    ucomisd %xmm14, %xmm15
    jbe .Lzero_flux
    movsd %xmm7, %xmm15
    ucomisd %xmm14, %xmm15
    jbe .Lzero_flux
    movsd %xmm4, %xmm15
    ucomisd %xmm14, %xmm15
    jbe .Lzero_flux
    movsd %xmm11, %xmm15
    ucomisd %xmm14, %xmm15
    jbe .Lzero_flux

    /* Riemann solver */
    /* a_s^2 = gamma_s * p_s / rho_s */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14      /* aL^2 */
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15      /* aR^2 */
    movsd %xmm14, %xmm16
    sqrtsd %xmm16, %xmm16    /* cL */
    movsd %xmm15, %xmm17
    sqrtsd %xmm17, %xmm17    /* cR */

    /* S_L = min(uL-cL, uR-cR) */
    movsd %xmm1, %xmm18
    subsd %xmm16, %xmm18
    movsd %xmm8, %xmm19
    subsd %xmm17, %xmm19
    minsd %xmm19, %xmm18     /* S_L */

    /* S_R = max(uL+cL, uR+cR) */
    movsd %xmm1, %xmm20
    addsd %xmm16, %xmm20
    movsd %xmm8, %xmm21
    addsd %xmm17, %xmm21
    maxsd %xmm21, %xmm20     /* S_R */

    /* E_s = 0.5*rho*|u|^2 + eps */
    movsd %xmm1, %xmm22
    mulsd %xmm1, %xmm22
    movsd %xmm2, %xmm23
    mulsd %xmm2, %xmm23
    addsd %xmm23, %xmm22
    movsd %xmm3, %xmm23
    mulsd %xmm3, %xmm23
    addsd %xmm23, %xmm22
    mulsd .Lhalf(%rip), %xmm22
    mulsd %xmm0, %xmm22
    addsd %xmm6, %xmm22      /* E_L */
    movsd %xmm8, %xmm23
    mulsd %xmm8, %xmm23
    movsd %xmm9, %xmm24
    mulsd %xmm9, %xmm24
    addsd %xmm24, %xmm23
    movsd %xmm10, %xmm24
    mulsd %xmm10, %xmm24
    addsd %xmm24, %xmm23
    mulsd .Lhalf(%rip), %xmm23
    mulsd %xmm7, %xmm23
    addsd %xmm13, %xmm23     /* E_R */

    /* U_L = (rhoL, rhoL*uL, E_L) */
    movsd %xmm0, %xmm25      /* U_L[0] */
    movsd %xmm0, %xmm26
    mulsd %xmm1, %xmm26      /* U_L[1] */
    movsd %xmm22, %xmm27     /* U_L[4] (energy) */

    /* U_R */
    movsd %xmm7, %xmm28
    movsd %xmm7, %xmm29
    mulsd %xmm8, %xmm29
    movsd %xmm23, %xmm30

    /* F_L = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (E_L+pL)*uL) */
    movsd %xmm0, %xmm31
    mulsd %xmm1, %xmm31      /* F[0] */
    movsd %xmm0, %xmm32
    mulsd %xmm1, %xmm32
    mulsd %xmm1, %xmm32
    addsd %xmm4, %xmm32      /* F[1] */
    movsd %xmm0, %xmm33
    mulsd %xmm1, %xmm33
    mulsd %xmm2, %xmm33      /* F[2] */
    movsd %xmm0, %xmm34
    mulsd %xmm1, %xmm34
    mulsd %xmm3, %xmm34      /* F[3] */
    movsd %xmm22, %xmm35
    addsd %xmm4, %xmm35
    mulsd %xmm1, %xmm35      /* F[4] */

    /* F_R similarly */
    movsd %xmm7, %xmm36
    mulsd %xmm8, %xmm36
    movsd %xmm7, %xmm37
    mulsd %xmm8, %xmm37
    mulsd %xmm8, %xmm37
    addsd %xmm11, %xmm37
    movsd %xmm7, %xmm38
    mulsd %xmm8, %xmm38
    mulsd %xmm9, %xmm38
    movsd %xmm7, %xmm39
    mulsd %xmm8, %xmm39
    mulsd %xmm10, %xmm39
    movsd %xmm23, %xmm40
    addsd %xmm11, %xmm40
    mulsd %xmm8, %xmm40

    /* Hybrid check */
    cmpl $0, -28(%rbp)
    je .Lnon_hybrid
    cmpl $0, -200(%rbp)
    je .Lnon_hybrid

    /* Hybrid Riemann */
    movsd %xmm18, %xmm41
    xorpd %xmm42, %xmm42
    ucomisd %xmm42, %xmm41
    jbe .Lhybrid_not_pos
    /* S_L > 0: use F_L */
    movsd %xmm31, %xmm42
    movsd %xmm32, %xmm43
    movsd %xmm33, %xmm44
    movsd %xmm34, %xmm45
    movsd %xmm35, %xmm46
    jmp .Lhybrid_done
.Lhybrid_not_pos:
    movsd %xmm20, %xmm41
    xorpd %xmm42, %xmm42
    ucomisd %xmm42, %xmm41
    jb .Lhybrid_neg
    /* S_L <= 0 and S_R < 0: use F_R */
    movsd %xmm36, %xmm42
    movsd %xmm37, %xmm43
    movsd %xmm38, %xmm44
    movsd %xmm39, %xmm45
    movsd %xmm40, %xmm46
    jmp .Lhybrid_done
.Lhybrid_neg:
    /* (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) */
    movsd %xmm20, %xmm41
    movsd %xmm18, %xmm42
    movsd %xmm41, %xmm43
    subsd %xmm42, %xmm43    /* denom */
    /* component 0 */
    movsd %xmm20, %xmm44
    mulsd %xmm31, %xmm44
    movsd %xmm18, %xmm45
    mulsd %xmm36, %xmm45
    subsd %xmm45, %xmm44
    movsd %xmm28, %xmm45
    subsd %xmm25, %xmm45
    movsd %xmm20, %xmm46
    mulsd %xmm18, %xmm46
    mulsd %xmm45, %xmm46
    addsd %xmm46, %xmm44
    divsd %xmm43, %xmm44
    movsd %xmm44, %xmm42
    /* component 1 */
    movsd %xmm20, %xmm44
    mulsd %xmm32, %xmm44
    movsd %xmm18, %xmm45
    mulsd %xmm37, %xmm45
    subsd %xmm45, %xmm44
    movsd %xmm29, %xmm45
    subsd %xmm26, %xmm45
    movsd %xmm20, %xmm46
    mulsd %xmm18, %xmm46
    mulsd %xmm45, %xmm46
    addsd %xmm46, %xmm44
    divsd %xmm43, %xmm44
    movsd %xmm44, %xmm43
    /* component 2 */
    movsd %xmm20, %xmm44
    mulsd %xmm33, %xmm44
    movsd %xmm18, %xmm45
    mulsd %xmm38, %xmm45
    subsd %xmm45, %xmm44
    /* U_R[2]=rhoR*vR, U_L[2]=rhoL*vL */
    movsd %xmm7, %xmm45
    mulsd %xmm9, %xmm45
    movsd %xmm0, %xmm46
    mulsd %xmm2, %xmm46
    subsd %xmm46, %xmm45
    movsd %xmm20, %xmm46
    mulsd %xmm18, %xmm46
    mulsd %xmm45, %xmm46
    addsd %xmm46, %xmm44
    divsd %xmm43, %xmm44
    movsd %xmm44, %xmm44
    /* component 3 */
    movsd %xmm20, %xmm44
    mulsd %xmm34, %xmm44
    movsd %xmm18, %xmm45
    mulsd %xmm39, %xmm45
    subsd %xmm45, %xmm44
    movsd %xmm7, %xmm45
    mulsd %xmm10, %xmm45
    movsd %xmm0, %xmm46
    mulsd %xmm3, %xmm46
    subsd %xmm46, %xmm45
    movsd %xmm20, %xmm46
    mulsd %xmm18, %xmm46
    mulsd %xmm45, %xmm46
    addsd %xmm46, %xmm44
    divsd %xmm43, %xmm44
    movsd %xmm44, %xmm44
    /* component 4 */
    movsd %xmm20, %xmm44
    mulsd %xmm35, %xmm44
    movsd %xmm18, %xmm45
    mulsd %xmm40, %xmm45
    subsd %xmm45, %xmm44
    movsd %xmm30, %xmm45
    subsd %xmm27, %xmm45
    movsd %xmm20, %xmm46
    mulsd %xmm18, %xmm46
    mulsd %xmm45, %xmm46
    addsd %xmm46, %xmm44
    divsd %xmm43, %xmm44
    movsd %xmm44, %xmm46
    jmp .Lhybrid_done
.Lnon_hybrid:
    /* Standard Riemann */
    /* q* = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd %xmm20, %xmm41
    subsd %xmm8, %xmm41      /* SR-uR */
    movsd %xmm18, %xmm42
    subsd %xmm1, %xmm42      /* SL-uL */
    movsd %xmm7, %xmm43
    mulsd %xmm8, %xmm43
    mulsd %xmm41, %xmm43     /* rhoR*uR*(SR-uR) */
    movsd %xmm0, %xmm44
    mulsd %xmm1, %xmm44
    mulsd %xmm42, %xmm44     /* rhoL*uL*(SL-uL) */
    subsd %xmm44, %xmm43
    addsd %xmm4, %xmm43
    subsd %xmm11, %xmm43     /* numerator */
    movsd %xmm7, %xmm44
    mulsd %xmm41, %xmm44
    movsd %xmm0, %xmm45
    mulsd %xmm42, %xmm45
    subsd %xmm45, %xmm44     /* denominator */
    divsd %xmm44, %xmm43     /* q* */

    /* N_s = S_s - u_s */
    movsd %xmm18, %xmm41
    subsd %xmm1, %xmm41      /* N_L */
    movsd %xmm20, %xmm42
    subsd %xmm8, %xmm42      /* N_R */

    /* D_s = S_s - q* */
    movsd %xmm18, %xmm44
    subsd %xmm43, %xmm44     /* D_L */
    movsd %xmm20, %xmm45
    subsd %xmm43, %xmm45     /* D_R */

    /* p* = rhoL*N_L*(q*-uL) + pL */
    movsd %xmm0, %xmm46
    mulsd %xmm41, %xmm46
    movsd %xmm43, %xmm47
    subsd %xmm1, %xmm47
    mulsd %xmm46, %xmm47
    addsd %xmm4, %xmm47      /* p* */

    /* U*_L = rhoL*N_L/D_L, (rhoL*N_L/D_L)*q*, rhoL*vL*N_L/D_L, rhoL*wL*N_L/D_L, (E_L*N_L + p*q* - pL*uL)/D_L */
    movsd %xmm0, %xmm48
    mulsd %xmm41, %xmm48
    divsd %xmm44, %xmm48     /* U*[0] */
    movsd %xmm48, %xmm49
    mulsd %xmm43, %xmm49     /* U*[1] */
    movsd %xmm0, %xmm50
    mulsd %xmm2, %xmm50
    mulsd %xmm41, %xmm50
    divsd %xmm44, %xmm50     /* U*[2] */
    movsd %xmm0, %xmm51
    mulsd %xmm3, %xmm51
    mulsd %xmm41, %xmm51
    divsd %xmm44, %xmm51     /* U*[3] */
    movsd %xmm22, %xmm52
    mulsd %xmm41, %xmm52
    movsd %xmm47, %xmm53
    mulsd %xmm43, %xmm53
    addsd %xmm53, %xmm52
    movsd %xmm4, %xmm53
    mulsd %xmm1, %xmm53
    subsd %xmm53, %xmm52
    divsd %xmm44, %xmm52     /* U*[4] */

    /* U*_R similarly */
    movsd %xmm7, %xmm53
    mulsd %xmm42, %xmm53
    divsd %xmm45, %xmm53
    movsd %xmm53, %xmm54
    mulsd %xmm43, %xmm54
    movsd %xmm7, %xmm55
    mulsd %xmm9, %xmm55
    mulsd %xmm42, %xmm55
    divsd %xmm45, %xmm55
    movsd %xmm7, %xmm56
    mulsd %xmm10, %xmm56
    mulsd %xmm42, %xmm56
    divsd %xmm45, %xmm56
    movsd %xmm23, %xmm57
    mulsd %xmm42, %xmm57
    movsd %xmm47, %xmm58
    mulsd %xmm43, %xmm58
    addsd %xmm58, %xmm57
    movsd %xmm11, %xmm58
    mulsd %xmm8, %xmm58
    subsd %xmm58, %xmm57
    divsd %xmm45, %xmm57

    /* Choose flux */
    xorpd %xmm58, %xmm58
    ucomisd %xmm58, %xmm18
    jae .Luse_FL
    /* S_L < 0 */
    ucomisd %xmm58, %xmm43
    jae .Luse_starL
    /* q* < 0 */
    ucomisd %xmm58, %xmm20
    jae .Luse_starR
    /* S_R < 0: use F_R */
    movsd %xmm36, %xmm42
    movsd %xmm37, %xmm43
    movsd %xmm38, %xmm44
    movsd %xmm39, %xmm45
    movsd %xmm40, %xmm46
    jmp .Lflux_done
.Luse_FL:
    movsd %xmm31, %xmm42
    movsd %xmm32, %xmm43
    movsd %xmm33, %xmm44
    movsd %xmm34, %xmm45
    movsd %xmm35, %xmm46
    jmp .Lflux_done
.Luse_starL:
    /* F_L + S_L*(U*_L - U_L) */
    movsd %xmm31, %xmm42
    movsd %xmm18, %xmm58
    movsd %xmm48, %xmm59
    subsd %xmm25, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm42
    movsd %xmm32, %xmm43
    movsd %xmm18, %xmm58
    movsd %xmm49, %xmm59
    subsd %xmm26, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm43
    movsd %xmm33, %xmm44
    movsd %xmm18, %xmm58
    movsd %xmm50, %xmm59
    movsd %xmm0, %xmm60
    mulsd %xmm2, %xmm60
    subsd %xmm60, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm44
    movsd %xmm34, %xmm45
    movsd %xmm18, %xmm58
    movsd %xmm51, %xmm59
    movsd %xmm0, %xmm60
    mulsd %xmm3, %xmm60
    subsd %xmm60, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm45
    movsd %xmm35, %xmm46
    movsd %xmm18, %xmm58
    movsd %xmm52, %xmm59
    subsd %xmm27, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm46
    jmp .Lflux_done
.Luse_starR:
    /* F_R + S_R*(U*_R - U_R) */
    movsd %xmm36, %xmm42
    movsd %xmm20, %xmm58
    movsd %xmm53, %xmm59
    subsd %xmm28, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm42
    movsd %xmm37, %xmm43
    movsd %xmm20, %xmm58
    movsd %xmm54, %xmm59
    subsd %xmm29, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm43
    movsd %xmm38, %xmm44
    movsd %xmm20, %xmm58
    movsd %xmm55, %xmm59
    movsd %xmm7, %xmm60
    mulsd %xmm9, %xmm60
    subsd %xmm60, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm44
    movsd %xmm39, %xmm45
    movsd %xmm20, %xmm58
    movsd %xmm56, %xmm59
    movsd %xmm7, %xmm60
    mulsd %xmm10, %xmm60
    subsd %xmm60, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm45
    movsd %xmm40, %xmm46
    movsd %xmm20, %xmm58
    movsd %xmm57, %xmm59
    subsd %xmm30, %xmm59
    mulsd %xmm58, %xmm59
    addsd %xmm59, %xmm46
    jmp .Lflux_done
.Lzero_flux:
    xorpd %xmm42, %xmm42
    xorpd %xmm43, %xmm43
    xorpd %xmm44, %xmm44
    xorpd %xmm45, %xmm45
    xorpd %xmm46, %xmm46
    jmp .Lflux_done
.Lhybrid_done:
.Lflux_done:

    /* Artificial viscosity */
    movsd -64(%rbp), %xmm58   /* cvisc */
    /* nu = C_v * max(u_A - u_B, 0) */
    movsd %xmm1, %xmm59
    subsd %xmm8, %xmm59
    xorpd %xmm60, %xmm60
    maxsd %xmm60, %xmm59
    mulsd %xmm58, %xmm59      /* nu */

    /* W_A - W_B = (rhoL-rhoR, rhoL*uL-rhoR*uR, rhoL*vL-rhoR*vR, rhoL*wL-rhoR*wR, E_L-E_R) */
    movsd %xmm0, %xmm60
    subsd %xmm7, %xmm60
    mulsd %xmm59, %xmm60
    addsd %xmm42, %xmm60
    movsd %xmm60, %xmm42
    movsd %xmm0, %xmm60
    mulsd %xmm1, %xmm60
    movsd %xmm7, %xmm61
    mulsd %xmm8, %xmm61
    subsd %xmm61, %xmm60
    mulsd %xmm59, %xmm60
    addsd %xmm43, %xmm60
    movsd %xmm60, %xmm43
    movsd %xmm0, %xmm60
    mulsd %xmm2, %xmm60
    movsd %xmm7, %xmm61
    mulsd %xmm9, %xmm61
    subsd %xmm61, %xmm60
    mulsd %xmm59, %xmm60
    addsd %xmm44, %xmm60
    movsd %xmm60, %xmm44
    movsd %xmm0, %xmm60
    mulsd %xmm3, %xmm60
    movsd %xmm7, %xmm61
    mulsd %xmm10, %xmm61
    subsd %xmm61, %xmm60
    mulsd %xmm59, %xmm60
    addsd %xmm45, %xmm60
    movsd %xmm60, %xmm45
    movsd %xmm22, %xmm60
    subsd %xmm23, %xmm60
    mulsd %xmm59, %xmm60
    addsd %xmm46, %xmm60
    movsd %xmm60, %xmm46

    /* Store flux: flux[5*f+v] */
    movq -72(%rbp), %rdi
    movq %r14, %rax
    imulq $5, %rax
    movsd %xmm42, (%rdi,%rax,8)
    movsd %xmm43, 8(%rdi,%rax,8)
    movsd %xmm44, 16(%rdi,%rax,8)
    movsd %xmm45, 24(%rdi,%rax,8)
    movsd %xmm46, 32(%rdi,%rax,8)

    incq %r14
    jmp .Lface_loop
.Lface_done:

    /* Epilogue */
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lzero:    .double 0.0
.Lone:     .double 1.0
.Lonethird: .double 0.3333333333333333
.Ltwo:     .double 2.0
.Lthree:   .double 3.0
.Lfour:    .double 4.0
.Lfive6th: .double 0.8333333333333334
.Lseven6th:.double 1.1666666666666667
.Leleven6th:.double 1.8333333333333333
.Lone6th:  .double 0.16666666666666666
.Lthirteen12:.double 1.0833333333333333
.Lquarter: .double 0.25
.Lhalf:    .double 0.5
.Leps:     .double 1e-36
.Leta:     .double 1e-99
.Lp1:      .double 0.1
.Lp2:      .double 0.6
.Lp3:      .double 0.3
.Lp10:     .double 0.10
.Lp50:     .double 0.50
.Lp75:     .double 0.75
.Lp85:     .double 0.85
.Labsmask: .quad 0x7fffffffffffffff, 0
