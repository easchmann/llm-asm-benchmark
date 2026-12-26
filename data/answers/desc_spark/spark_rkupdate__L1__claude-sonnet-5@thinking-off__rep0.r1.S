/* call-id: 400373 */
.globl spark_rkupdate
.text
.align 16
.type spark_rkupdate,@function
spark_rkupdate:
    /* integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
       xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle */
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %r12
    pushq   %r13

    divsd   %xmm1, %xmm0        /* xmm0 = dt/dx */
    xorpd   %xmm1, %xmm1
    subsd   %xmm0, %xmm1        /* xmm1 = -(dt/dx) = negdtdx */

    /* Stack layout (offsets from rsp after sub):
       0   c1
       8   c2
       16  c3
       24  smalldens
       32  smalle
       40  negdtdx
       48  half (0.5)
       56  pad
       64..104  U0[0..4]   (5*8=40 bytes: 64,72,80,88,96)
       104..144 Us[0..4]   (104,112,120,128,136)
       144..184 term[0..4] (144,152,160,168,176)
       total needed: 184 -> round up to 192
    */
    subq    $192, %rsp
    movsd   %xmm2, 0(%rsp)
    movsd   %xmm3, 8(%rsp)
    movsd   %xmm4, 16(%rsp)
    movsd   %xmm5, 24(%rsp)
    movsd   %xmm6, 32(%rsp)
    movsd   %xmm1, 40(%rsp)

    /* store constant 0.5 */
    movl    $0x3FE00000, %eax
    shlq    $32, %rax
    movq    %rax, 48(%rsp)

    xorq    %r8, %r8            /* i = 0 */

.Lloop:
    movq    %r8, %r9
    imulq   $6, %r9, %r9
    leaq    (%rsi,%r9,8), %r10  /* &s0[6*i] */
    leaq    (%rdx,%r9,8), %r11  /* &s[6*i] */

    movq    %r8, %rax
    imulq   $5, %rax, %rax
    leaq    (%rcx,%rax,8), %r12 /* &flux[5*i] left face */
    leaq    40(%r12), %r13      /* &flux[5*(i+1)] right face */

    /* --- U0 --- */
    movsd   0(%r10), %xmm0      /* rho0 */
    movsd   8(%r10), %xmm1      /* vx0 */
    movsd   16(%r10), %xmm2     /* vy0 */
    movsd   24(%r10), %xmm3     /* vz0 */
    movsd   32(%r10), %xmm4     /* E0 */
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm4
    movsd   %xmm0, 64(%rsp)
    movsd   %xmm1, 72(%rsp)
    movsd   %xmm2, 80(%rsp)
    movsd   %xmm3, 88(%rsp)
    movsd   %xmm4, 96(%rsp)

    /* --- Us --- */
    movsd   0(%r11), %xmm0      /* rho */
    movsd   8(%r11), %xmm1      /* vx */
    movsd   16(%r11), %xmm2     /* vy */
    movsd   24(%r11), %xmm3     /* vz */
    movsd   32(%r11), %xmm4     /* E */
    mulsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm2
    mulsd   %xmm0, %xmm3
    mulsd   %xmm0, %xmm4
    movsd   %xmm0, 104(%rsp)
    movsd   %xmm1, 112(%rsp)
    movsd   %xmm2, 120(%rsp)
    movsd   %xmm3, 128(%rsp)
    movsd   %xmm4, 136(%rsp)

    /* --- term k = negdtdx * (flux[right][k] - flux[left][k]) --- */
    movsd   40(%rsp), %xmm7     /* negdtdx */

    movsd   0(%r13), %xmm0
    subsd   0(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   8(%r13), %xmm0
    subsd   8(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 152(%rsp)

    movsd   16(%r13), %xmm0
    subsd   16(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   24(%r13), %xmm0
    subsd   24(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 168(%rsp)

    movsd   32(%r13), %xmm0
    subsd   32(%r12), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, 176(%rsp)

    /* --- W[k] = c1*U0[k] + c2*Us[k] + c3*term[k] --- */
    movsd   0(%rsp), %xmm6      /* c1 */
    movsd   8(%rsp), %xmm7      /* c2 */
    movsd   16(%rsp), %xmm8     /* c3 */

    /* W0 -> xmm0 */
    movsd   64(%rsp), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   104(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm0
    movsd   144(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm0

    /* W1 -> xmm1 */
    movsd   72(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   112(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm1
    movsd   152(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm1

    /* W2 -> xmm2 */
    movsd   80(%rsp), %xmm2
    mulsd   %xmm6, %xmm2
    movsd   120(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm2
    movsd   160(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm2

    /* W3 -> xmm3 */
    movsd   88(%rsp), %xmm3
    mulsd   %xmm6, %xmm3
    movsd   128(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm3
    movsd   168(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm3

    /* W4 -> xmm4 */
    movsd   96(%rsp), %xmm4
    mulsd   %xmm6, %xmm4
    movsd   136(%rsp), %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm4
    movsd   176(%rsp), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   %xmm9, %xmm4

    /* rho' = max(W0, smalldens) -> xmm0 */
    movsd   24(%rsp), %xmm5
    maxsd   %xmm5, %xmm0

    /* vx',vy',vz' = W1/rho', W2/rho', W3/rho' */
    divsd   %xmm0, %xmm1
    divsd   %xmm0, %xmm2
    divsd   %xmm0, %xmm3

    /* E' = max(W4/rho', smalle) */
    divsd   %xmm0, %xmm4
    movsd   32(%rsp), %xmm5
    maxsd   %xmm5, %xmm4

    /* e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6         /* vx'^2 */
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7          /* vy'^2 */
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7           /* vz'^2 */
    addsd   %xmm7, %xmm6            /* sum sq in xmm6 */
    movsd   48(%rsp), %xmm7          /* 0.5 */
    mulsd   %xmm7, %xmm6              /* 0.5*sumsq */
    movsd   %xmm4, %xmm7
    subsd   %xmm6, %xmm7               /* E' - 0.5*sumsq */
    movsd   32(%rsp), %xmm6              /* smalle */
    maxsd   %xmm6, %xmm7                  /* xmm7 = e' */

    /* store results: rho', vx', vy', vz', E', e' */
    movsd   %xmm0, 0(%r11)
    movsd   %xmm1, 8(%r11)
    movsd   %xmm2, 16(%r11)
    movsd   %xmm3, 24(%r11)
    movsd   %xmm4, 32(%r11)
    movsd   %xmm7, 40(%r11)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    addq    $192, %rsp
    popq    %r13
    popq    %r12
.Lret:
    ret
.size spark_rkupdate, .-spark_rkupdate
