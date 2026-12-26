/* call-id: 484728 */
/*
 * void scal(long n, double a, double *x);
 *
 * Multiplies each of the n doubles at x by a, in place.
 *
 * System V AMD64 (Linux):   n -> %rdi,  a -> %xmm0 (low double),  x -> %rsi
 * Instruction set: AVX / AVX2 (no AVX-512). Leaf function, no calls.
 * All XMM/YMM registers are caller-saved in this ABI, so clobbering
 * %xmm0, %xmm15, %ymm0, %ymm1 is fine.
 */
    .text
    .p2align 4
    .globl scal
    .type  scal, @function
scal:
    /* Build the multiplier constants before %xmm0/scratch are touched.
     * xmm15 = [a, a]      (used by the 2-wide and scalar tails)
     * ymm1  = [a, a, a, a](used by the 4-wide main loop)            */
    vmovddup     %xmm0, %xmm15          /* AVX: duplicate low double   */
    vbroadcastsd %xmm0, %ymm1           /* AVX2: xmm -> ymm broadcast  */

    /* ---- main loop: 4 doubles (32 bytes) per iteration ---- */
    cmpq $4, %rdi
    jb   .Ltail2
.Lloop4:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1,  %ymm0, %ymm0
    vmovupd %ymm0,  (%rsi)
    addq $32, %rsi
    subq $4,  %rdi
    cmpq $4,  %rdi
    jae  .Lloop4

.Ltail2:
    /* ---- 0..3 elements remain: handle 2 at a time ---- */
    cmpq $2, %rdi
    jb   .Ltail1
    vmovupd (%rsi), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovupd %xmm0,  (%rsi)
    addq $16, %rsi
    subq $2,  %rdi

.Ltail1:
    /* ---- final element, if n was odd ---- */
    testq %rdi, %rdi
    jz    .Ldone
    vmulsd (%rsi), %xmm15, %xmm0        /* xmm0 = a * x[i]  */
    vmovsd %xmm0,  (%rsi)

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
