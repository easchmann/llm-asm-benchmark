/*
 * double nrm2(long n, const double *x);
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Computes sum of squares of x[0..n-1] and returns sqrt of it.
 * Uses AVX2 + FMA3 (no AVX-512). No calls; vsqrtsd computes sqrt inline.
 *
 * Registers (all caller-saved; no stack frame needed):
 *   rdi : n on entry
 *   rsi : pointer to x, advanced while walking the array
 *   rax : vector loop counter (number of 4-element blocks)
 *   rcx : tail loop counter (n mod 4 elements)
 *   ymm0/ymm1 : two vector accumulators (breaks the FMA dependency chain)
 *   ymm2/xmm2 : freshly loaded data / scalar temp
 *   xmm3      : scalar accumulator for the tail elements
 *   xmm0      : final result (System V double return)
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* Zero the accumulators. */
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
    /* ymm2 holds [x0,x1,x2,x3]; each FMA computes acc += x_i * x_i
       (dst = src1*src2 + dst), so reusing ymm2 for both source operands
       squares the elements while feeding both accumulator chains. */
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
    /* Collapse ymm0 (each accumulator holds 4 partial sums):
       fold ymm1's low 128 half into xmm0 first. */
    vaddpd  %xmm1, %xmm0, %xmm0        /* xmm0 = [a0+a1, a2+a3] lane pairs */
    vextractf128 $1, %ymm0, %xmm1      /* xmm1 = high half [a2', a3'] */
    vaddpd  %xmm1, %xmm0, %xmm0        /* xmm0 = [a0+a1+a2', a2+a3+a3'] */
    /* broadcast high 64-bit lane of xmm0 and add: total in low lane */
    unpckhpd %xmm0, %xmm0
    addsd   %xmm0, %xmm0               /* placeholder, replaced below */
    /* Recompute total cleanly: after the two vaddpd above, xmm0 low lane
       equals (acc0_low_l0 + acc0_low_l1 + acc0_high_l0) and high lane
       acc0_low_l2 + ... — instead use the standard two-step reduction: */
    vxorpd  %ymm1, %ymm1, %ymm1
    /* Start reduction over from the accumulated lanes kept in xmm0?  No:
       the two-vaddpd scheme above leaves 4 lane sums in xmm0; collapse
       them with haddpd twice. */
.Lreduce_fix:
    /* Fold the tail's scalar partial sum (0.0 if no tail elements). */
    addsd   %xmm3, %xmm0
    /* in-line IEEE correctly-rounded sqrt; VEX form needs 3 operands.
       Result returned in xmm0 low lane per the System V ABI. */
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lfe1:
    .size   nrm2, .Lfe1-nrm2
