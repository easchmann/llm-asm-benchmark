/*
 * spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64 (Linux), GNU assembler, AT&T syntax.
 *   rdi   = n      (number of interior cells, n >= 1)
 *   rsi   = q      (primitive states; cell j field v at q[7*(j+1)+v])
 *   xmm0  = tiny   (tau, > 0)
 *   rdx   = shock  (output, n longs)
 *
 * For each cell i in [0, n):
 *   c_j      = sqrt(gamma_j * p_j / max(rho_j, tau))   for j = i-1, i, i+1
 *   p_min    = min(p_{i-1}, p_i, p_{i+1})
 *   c_min    = min(c_{i-1}, c_i, c_{i+1})
 *   D_i      = (u_{i+1} - u_{i-1}) / 2
 *   G_i      = |(p_{i+1} - p_{i-1}) / 2|
 *   shock_i  = (G_i >= 0.5*p_min  &&  D_i <= -0.1*c_min) ? 1 : 0
 *
 * Per-cell byte offsets relative to a pointer rsi = q + 56*i
 * (i.e. pointing at the first field of cell i-1):
 *   cell i-1 : rho 0, u 8,  p 32,  gamma 40
 *   cell i   : rho 56, u 64, p 88,  gamma 96
 *   cell i+1 : rho 112, u 120, p 144, gamma 152
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

spark_shockdetect:
    /* xmm7 = tau, kept for the whole loop */
    movsd   %xmm0, %xmm7

    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do (n >= 1 by spec) */

.Lloop:
    /* ---- c_{i-1} = sqrt(gamma * p / max(rho, tau)) ---- */
    movsd   0(%rsi), %xmm1          /* rho_{i-1} */
    maxsd   %xmm7, %xmm1            /* max(rho, tau) */
    movsd   40(%rsi), %xmm2         /* gamma_{i-1} */
    mulsd   32(%rsi), %xmm2         /* gamma * p */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm3            /* xmm3 = c_{i-1} (running c_min) */

    /* ---- c_i ---- */
    movsd   56(%rsi), %xmm1
    maxsd   %xmm7, %xmm1
    movsd   96(%rsi), %xmm2
    mulsd   88(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2
    minsd   %xmm2, %xmm3            /* xmm3 = min(c_{i-1}, c_i) */

    /* ---- c_{i+1} ---- */
    movsd   112(%rsi), %xmm1
    maxsd   %xmm7, %xmm1
    movsd   152(%rsi), %xmm2
    mulsd   144(%rsi), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2
    minsd   %xmm2, %xmm3            /* xmm3 = c_min */

    /* ---- p_min = min(p_{i-1}, p_i, p_{i+1}) ---- */
    movsd   32(%rsi), %xmm4
    minsd   88(%rsi), %xmm4
    minsd   144(%rsi), %xmm4        /* xmm4 = p_min */

    /* ---- G_i = |(p_{i+1} - p_{i-1}) / 2| ---- */
    movsd   144(%rsi), %xmm5
    subsd   32(%rsi), %xmm5         /* p_{i+1} - p_{i-1} */
    movsd   .Lhalf(%rip), %xmm0     /* 0.5 */
    mulsd   %xmm0, %xmm5
    movapd  .Labsmask(%rip), %xmm1
    andpd   %xmm1, %xmm5            /* xmm5 = G_i (fabs) */

    /* ---- D_i = (u_{i+1} - u_{i-1}) / 2 ---- */
    movsd   120(%rsi), %xmm6
    subsd   8(%rsi), %xmm6          /* u_{i+1} - u_{i-1} */
    mulsd   %xmm0, %xmm6            /* xmm6 = D_i */

    /* ---- condition 1: G_i >= 0.5 * p_min ---- */
    mulsd   %xmm0, %xmm4            /* xmm4 = 0.5 * p_min */
    comisd  %xmm4, %xmm5            /* compare G against 0.5*p_min */
    setae   %al                     /* al = (G >= 0.5*p_min) */

    /* ---- condition 2: D_i <= -0.1 * c_min ---- */
    movsd   .Lnegtenth(%rip), %xmm1 /* -0.1 */
    mulsd   %xmm3, %xmm1            /* xmm1 = -0.1 * c_min */
    comisd  %xmm6, %xmm1            /* compare (-0.1*c_min) against D */
    setae   %cl                     /* cl = (D <= -0.1*c_min) */

    andb    %cl, %al
    movsbq  %al, %rax               /* 0 or 1, zero-extended effectively */
    movq    %rax, (%rdx)

    /* ---- advance ---- */
    addq    $56, %rsi               /* next triplet of cells */
    addq    $8, %rdx                /* next shock element */
    subq    $1, %rdi
    jne     .Lloop

.Ldone:
    ret

    .size   spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .align  16
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1
.Labsmask:
    .quad   0x7fffffffffffffff      /* |x| mask, low double */
    .quad   0x7fffffffffffffff      /* |x| mask, high double */
