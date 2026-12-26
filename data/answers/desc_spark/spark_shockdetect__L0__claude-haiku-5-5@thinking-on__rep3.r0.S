/* spark_shockdetect: x86-64 SysV implementation, GNU as (AT&T syntax).
 *
 * Args: rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
 *
 * Cell i-1 of q starts at byte offset 56*i (7 doubles per cell), so
 * r8 walks through q one cell per outer iteration. Within an outer
 * iteration, r8 points at cell i-1, r8+56 at cell i, r8+112 at cell i+1.
 *
 * MINSD/MAXSD operand order is chosen to match the C ternaries exactly,
 * including NaN behaviour:
 *   minsd %src,%dst  -> dst = (dst < src) ? dst : src
 *   maxsd %src,%dst  -> dst = (dst > src) ? dst : src
 * Comparisons use COMISD + SETAE, which is false when either operand is NaN.
 */

    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    /* constants */
    movabsq $0x3FE0000000000000, %rax      /* 0.5 */
    movq    %rax, %xmm9
    movabsq $0xBFB999999999999A, %rax      /* -0.1 */
    movq    %rax, %xmm13
    movabsq $0x7FEFFFFFFFFFFFFF, %rax      /* DBL_MAX */
    movq    %rax, %xmm11
    movabsq $0x7FFFFFFFFFFFFFFF, %rax      /* fabs mask */
    movq    %rax, %xmm12

    movapd  %xmm0, %xmm8                   /* tiny */

    xorl    %ecx, %ecx                     /* i = 0 */
    movq    %rsi, %r8                      /* r8 -> cell i-1 */

.Louter:
    movapd  %xmm11, %xmm4                  /* minp = DBL_MAX */
    movapd  %xmm11, %xmm5                  /* minc = DBL_MAX */

    movq    %r8, %r9                       /* inner cell pointer */
    movl    $3, %r10d                      /* ii = i-1, i, i+1 */
.Linner:
    movsd   32(%r9), %xmm1                 /* p  = PRES */
    movsd   (%r9), %xmm2                   /* r  = DENS */
    movsd   40(%r9), %xmm3                 /* gamma = GAMC */
    maxsd   %xmm8, %xmm2                   /* r > tiny ? r : tiny */
    mulsd   %xmm1, %xmm3                   /* gamma * p */
    divsd   %xmm2, %xmm3                   /* / max(r,tiny) */
    sqrtsd  %xmm3, %xmm3                   /* c = sound */
    minsd   %xmm1, %xmm4                   /* minp = minp < p ? minp : p */
    minsd   %xmm3, %xmm5                   /* minc = minc < c ? minc : c */
    addq    $56, %r9
    decl    %r10d
    jnz     .Linner

    /* divv = 0.5 * (VELX(i+1) - VELX(i-1)) */
    movsd   120(%r8), %xmm0
    subsd   8(%r8), %xmm0
    mulsd   %xmm9, %xmm0

    /* gradp = |0.5 * (PRES(i+1) - PRES(i-1))| */
    movsd   144(%r8), %xmm1
    subsd   32(%r8), %xmm1
    mulsd   %xmm9, %xmm1
    andpd   %xmm12, %xmm1

    /* cond1: gradp >= 0.5 * minp */
    mulsd   %xmm9, %xmm4
    comisd  %xmm4, %xmm1                   /* flags for xmm1 vs xmm4 */
    setae   %al

    /* cond2: -(0.1 * minc) >= divv
       (-0.1) * minc is exactly -(0.1 * minc) under round-to-nearest. */
    mulsd   %xmm13, %xmm5
    comisd  %xmm0, %xmm5                   /* flags for xmm5 vs xmm0 */
    setae   %r11b

    andb    %r11b, %al
    movzbq  %al, %rax
    movq    %rax, (%rdx,%rcx,8)            /* shock[i] */

    addq    $56, %r8                       /* advance window to cell i */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
