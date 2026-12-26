/*
 * double nrm2(long n, const double *x);
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Computes the sum of squares of x[0..n-1] and returns the square root.
 * Uses AVX / AVX2 + FMA3 (no AVX-512). sqrt is computed in-line with
 * vsqrtsd, so no function calls are made.
 *
 * Registers (all caller-saved; no stack frame needed):
 *   rdi : n on entry
 *   rsi : pointer to x, advanced while walking the array
 *   rax : vector loop counter (number of 4-element blocks)
 *   rcx : tail loop counter (n mod 4 elements)
 *   ymm0/ymm1 : two vector accumulators (breaks the FMA dependency chain)
 *   ymm2/xmm2 : freshly loaded data / scalar temp
 *   xmm3      : scalar accumulator for the tail elements
 *   xmm0      : final reduced sum, then the sqrt result (System V return)
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* Zero the accumulators (also init the tail accumulator to 0.0 so
       the final addsd is safe even when there is no tail). */
    vxorpd  %xmm3, %xmm3, %xmm3        /* tail scalar accumulator = 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0        /* vector accumulator 1 = 0.0 */
    vxorpd  %ymm1, %ymm1, %ymm1        /* vector accumulator 2 = 0.0 */

    /* m = n / 4  (number of full 4-element vector blocks) */
    mov     %rdi, %rax
    shr     $2, %rax
    test    %rax, %rax
    je      .Ltail                     /* n < 4: no vector iterations */

.Lvec:
    vmovupd (%rsi), %ymm2              /* load x[4k..4k+3], unaligned OK */
    /* Each FMA computes acc += x_i * x_i (dst = src1*src2 + dst), so
       using ymm2 as both source operands squares the elements while
       the shared load feeds both independent accumulator chains. */
    vfmadd231pd %ymm2, %ymm2, %ymm0    /* acc0 += x_i * x_i */
    vfmadd231pd %ymm2, %ymm2, %ymm1    /* acc1 += x_i * x_i */
    add     $32, %rsi                  /* advance 4 doubles */
    dec     %rax
    jne     .Lvec

    /* rsi now points at element 4*m == element n - (n mod 4). */
.Ltail:
    mov     %rdi, %rcx
    and     $3, %rcx                   /* remainder = n mod 4 */
    test    %rcx, %rcx
    je      .Lreduce

.Ltail_loop:
    movsd   (%rsi), %xmm2              /* x[i] */
    add     $8, %rsi
    mulsd   %xmm2, %xmm2               /* x[i]^2 */
    addsd   %xmm2, %xmm3               /* tail_acc += x[i]^2 */
    dec     %rcx
    jne     .Ltail_loop

.Lreduce:
    /* Horizontal reduction of the two 4-lane accumulators.
       ymm0 lanes: a0..a3, ymm1 lanes: b0..b3 (all partial sums). */
    vextractf128 $1, %ymm0, %xmm1      /* xmm1 = [a2, a3] */
    vaddpd  %xmm1, %xmm0, %xmm0        /* xmm0 = [a0+a2, a1+a3] */
    vextractf128 $1, %ymm1, %xmm1      /* xmm1 = [b2, b3] */
    vaddpd  %xmm1, %xmm0, %xmm0        /* xmm0 = [a0+a2+b0+b2, a1+a3+b1+b3] */
    /* vhaddpd: dst lane0 = dst lane1 + dst lane0, i.e. the total sum of
       both remaining lanes ends up in the low 64 bits. */
    vhaddpd %xmm0, %xmm0, %xmm0        /* xmm0.lane0 = grand total */

    /* Fold in the tail's scalar partial sum (0.0 if no tail elements). */
    addsd   %xmm3, %xmm0

    /* In-line IEEE correctly-rounded square root of the low lane. */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lfe1:
    .size   nrm2, .Lfe1-nrm2
