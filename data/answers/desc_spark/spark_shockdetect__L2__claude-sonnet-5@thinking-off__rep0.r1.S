/* call-id: 875560 */
/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q layout: cell i (range -1..n) at offset 7*(i+1) doubles.
 *   [0]=rho [1]=u [2]=v [3]=w [4]=p [5]=gamma [6]=eint
 *
 * sound speed c_j = sqrt(gamma_j * p_j / max(rho_j, tiny))
 *
 * For i in [0,n):
 *   p_min = min(p[i-1],p[i],p[i+1])
 *   c_min = min(c[i-1],c[i],c[i+1])
 *   D = 0.5*(u[i+1]-u[i-1])
 *   G = fabs(0.5*(p[i+1]-p[i-1]))
 *   shock[i] = (G >= 0.5*p_min) && (D <= -0.1*c_min) ? 1 : 0
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function

spark_shockdetect:
    /* stash tiny in red zone, then into xmm15 which we keep for whole loop */
    movsd   %xmm0, -8(%rsp)
    movsd   -8(%rsp), %xmm15

    xorq    %rcx, %rcx        /* i = 0 */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* r9 = &q[7*i]  (pointer to cell i-1 start, in doubles -> *8 bytes) */
    movq    %rcx, %rax
    imulq   $7, %rax, %r8
    leaq    (%rsi,%r8,8), %r9

    /* ---- c_{i-1} ---- */
    movsd   32(%r9), %xmm3     /* p_{i-1} */
    movsd   40(%r9), %xmm4     /* gamma_{i-1} */
    movsd   0(%r9), %xmm1      /* rho_{i-1} */

    movsd   %xmm1, %xmm13
    maxsd   %xmm15, %xmm13     /* max(rho_{i-1}, tiny) */
    movsd   %xmm4, %xmm14
    mulsd   %xmm3, %xmm14      /* gamma_{i-1}*p_{i-1} */
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm14     /* c_{i-1} */
    movsd   %xmm14, -16(%rsp)

    /* ---- c_i ---- */
    movsd   88(%r9), %xmm7     /* p_i */
    movsd   96(%r9), %xmm8     /* gamma_i */
    movsd   56(%r9), %xmm5     /* rho_i */

    movsd   %xmm5, %xmm13
    maxsd   %xmm15, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm7, %xmm14
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm14     /* c_i */
    movsd   %xmm14, -24(%rsp)

    /* ---- c_{i+1} ---- */
    movsd   144(%r9), %xmm11   /* p_{i+1} */
    movsd   152(%r9), %xmm12   /* gamma_{i+1} */
    movsd   112(%r9), %xmm9    /* rho_{i+1} */

    movsd   %xmm9, %xmm13
    maxsd   %xmm15, %xmm13
    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm14     /* c_{i+1} */
    movsd   %xmm14, -32(%rsp)

    /* reload the three c values */
    movsd   -16(%rsp), %xmm1   /* c_{i-1} */
    movsd   -24(%rsp), %xmm2   /* c_i */
    movsd   -32(%rsp), %xmm0   /* c_{i+1} */

    /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
    minsd   %xmm2, %xmm1
    minsd   %xmm0, %xmm1       /* xmm1 = c_min */

    /* reload p values */
    movsd   32(%r9), %xmm3     /* p_{i-1} */
    movsd   88(%r9), %xmm7     /* p_i */
    movsd   144(%r9), %xmm11   /* p_{i+1} */

    /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
    movsd   %xmm3, %xmm4
    minsd   %xmm7, %xmm4
    minsd   %xmm11, %xmm4      /* xmm4 = p_min */

    /* G = fabs(0.5*(p_{i+1}-p_{i-1})) */
    movsd   %xmm11, %xmm5
    subsd   %xmm3, %xmm5       /* p_{i+1}-p_{i-1} */

    movq    $0x3FE0000000000000, %rax  /* 0.5 as double bits */
    movq    %rax, %xmm6

    mulsd   %xmm6, %xmm5       /* 0.5*(p_{i+1}-p_{i-1}) */

    movq    $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm8
    andpd   %xmm8, %xmm5       /* G = fabs(...) */

    /* 0.5*p_min */
    movsd   %xmm4, %xmm9
    mulsd   %xmm6, %xmm9       /* 0.5*p_min */

    /* cond1 = G >= 0.5*p_min */
    comisd  %xmm9, %xmm5
    setae   %r10b

    /* reload u values */
    movsd   8(%r9), %xmm10      /* u_{i-1} */
    movsd   120(%r9), %xmm12     /* u_{i+1} */

    /* D = 0.5*(u_{i+1}-u_{i-1}) */
    movsd   %xmm12, %xmm13
    subsd   %xmm10, %xmm13
    mulsd   %xmm6, %xmm13       /* D */

    /* -0.1*c_min */
    movq    $0xBFB999999999999A, %rax  /* -0.1 as double bits */
    movq    %rax, %xmm14
    mulsd   %xmm1, %xmm14       /* -0.1*c_min */

    /* cond2 = D <= -0.1*c_min  <=>  (-0.1*c_min) >= D */
    comisd  %xmm13, %xmm14
    setae   %r11b

    andb    %r11b, %r10b
    movzbq  %r10b, %rax
    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect
