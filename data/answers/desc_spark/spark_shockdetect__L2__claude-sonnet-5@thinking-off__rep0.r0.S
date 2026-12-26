/* call-id: 469401 */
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
    /* save tiny */
    movsd   %xmm0, -8(%rsp)   /* use red zone to stash tiny temporarily (we'll move to a reg-safe spot) */

    /* We need tiny available throughout the loop; keep it in xmm15 (callee can clobber XMM freely) */
    movsd   -8(%rsp), %xmm15

    xorq    %rcx, %rcx        /* i = 0 */

    /* rsi = q, rdx = shock, rdi = n */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* compute cell indices: i-1, i, i+1 correspond to q indices (i-1+1)=i, i+1, i+2 */
    /* base offset for cell k (k = i-1,i,i+1) in doubles: 7*(k+1) */
    /* For i-1: k+1 = i   -> offset = 7*i doubles
       For i  : k+1 = i+1 -> offset = 7*(i+1) doubles
       For i+1: k+1 = i+2 -> offset = 7*(i+2) doubles
    */

    movq    %rcx, %rax
    imulq   $7, %rax, %r8     /* r8 = 7*i  -> base for cell i-1, in doubles */
    leaq    (%rsi,%r8,8), %r9 /* r9 = &q[7*i]  (pointer to cell i-1 start) */

    /* cell i-1 fields */
    movsd   0(%r9), %xmm1     /* rho_{i-1} */
    movsd   8(%r9), %xmm2     /* u_{i-1} */
    movsd   32(%r9), %xmm3    /* p_{i-1} */
    movsd   40(%r9), %xmm4    /* gamma_{i-1} */

    /* cell i fields: offset +7 doubles = +56 bytes from r9 */
    movsd   56(%r9), %xmm5    /* rho_i */
    movsd   64(%r9), %xmm6    /* u_i (unused but fine) */
    movsd   88(%r9), %xmm7    /* p_i */
    movsd   96(%r9), %xmm8    /* gamma_i */

    /* cell i+1 fields: offset +14 doubles = +112 bytes from r9 */
    movsd   112(%r9), %xmm9   /* rho_{i+1} */
    movsd   120(%r9), %xmm10 /* u_{i+1} */
    movsd   144(%r9), %xmm11 /* p_{i+1} */
    movsd   152(%r9), %xmm12 /* gamma_{i+1} */

    /* compute c_{i-1} = sqrt(gamma*p / max(rho,tiny)) */
    /* max(rho,tiny) */
    movsd   %xmm1, %xmm0
    maxsd   %xmm15, %xmm0
    mulsd   %xmm4, %xmm3      /* xmm3 = gamma_{i-1}*p_{i-1} ; note p_{i-1} was in xmm3, now overwritten with product */
    /* careful: we need p_{i-1} later for p_min and G; save it before overwrite */
    /* redo properly below using separate regs to avoid clobbering needed values */

    /* ---- restart this block cleanly using distinct temp regs ---- */

    /* reload needed raw values to avoid clobber issues from above (safe, cheap) */
    movsd   32(%r9), %xmm3     /* p_{i-1} */
    movsd   40(%r9), %xmm4     /* gamma_{i-1} */
    movsd   0(%r9), %xmm1      /* rho_{i-1} */

    movsd   %xmm1, %xmm13
    maxsd   %xmm15, %xmm13     /* max(rho_{i-1}, tiny) */
    movsd   %xmm4, %xmm14
    mulsd   %xmm3, %xmm14      /* gamma_{i-1}*p_{i-1} */
    divsd   %xmm13, %xmm14     /* /max(rho,tiny) */
    sqrtsd  %xmm14, %xmm14     /* c_{i-1} */
    movsd   %xmm14, -16(%rsp)  /* store c_{i-1} to stack temp (red zone) */

    /* c_i */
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

    /* c_{i+1} */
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
    minsd   %xmm2, %xmm1       /* xmm1 = min(c_{i-1}, c_i) */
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
    movsd   $0x3FE0000000000000, %xmm6  /* placeholder, replaced below */
    /* load 0.5 constant properly */
    movq    $0x3FE0000000000000, %rax
    movq    %rax, %xmm6
    mulsd   %xmm6, %xmm5       /* 0.5*(p_{i+1}-p_{i-1}) */
    /* fabs via andpd with mask */
    movq    $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm8
    andpd   %xmm8, %xmm5       /* G */

    /* 0.5*p_min */
    movsd   %xmm4, %xmm9
    mulsd   %xmm6, %xmm9       /* 0.5*p_min */

    /* cond1 = G >= 0.5*p_min  -> compare G,0.5pmin: use comisd (G >= thr) */
    comisd  %xmm9, %xmm5
    setae   %r10b              /* r10b = 1 if G >= 0.5*p_min */

    /* reload u values */
    movsd   8(%r9), %xmm10      /* u_{i-1} */
    movsd   120(%r9), %xmm12     /* u_{i+1} */

    /* D = 0.5*(u_{i+1}-u_{i-1}) */
    movsd   %xmm12, %xmm13
    subsd   %xmm10, %xmm13
    mulsd   %xmm6, %xmm13       /* D */

    /* -0.1*c_min */
    movq    $0xBFB999999999999A, %rax  /* -0.1 in double */
    movq    %rax, %xmm14
    mulsd   %xmm1, %xmm14       /* -0.1*c_min */

    /* cond2 = D <= -0.1*c_min */
    comisd  %xmm13, %xmm14      /* compare xmm14(thr), xmm13(D): flags for xmm14 vs xmm13 */
    /* comisd dst(=xmm14? ) Actually comisd a,b computes flags for a (CF/ZF) comparing a>=b etc.
       We want D <= thr  <=>  thr >= D. comisd a, b sets flags as if a - b;
       AT&T: comisd %xmm13, %xmm14 computes xmm14 - xmm13, flags reflect xmm14 vs xmm13.
       We want thr >= D  i.e. xmm14 >= xmm13 -> setae after comisd %xmm13,%xmm14 */
    setae   %r11b

    andb    %r11b, %r10b        /* combined condition */
    movzbq  %r10b, %rax
    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect
