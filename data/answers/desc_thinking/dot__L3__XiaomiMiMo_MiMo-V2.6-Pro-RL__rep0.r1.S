/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64, Linux, System V ABI:
 *   n  -> rdi          (at least 1)
 *   x  -> rsi
 *   y  -> rdx
 *   result -> xmm0
 *
 * Vectorized with 256-bit (4 double) lanes using AVX.
 * Main loop consumes 8 elements per iteration with two independent
 * accumulators; 4/2/1 remaining elements are handled with 256/128-bit
 * and scalar tail code.
 *
 * NOTE: VEX-encoded 128-bit instructions zero the upper 128 bits of the
 * destination YMM register.  Therefore every partial-width add into a
 * live accumulator must either use full-width (ymm) operands or happen
 * at the very end of the reduction.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        vxorpd  %ymm4, %ymm4, %ymm4        /* accumulator A (4 doubles)  */
        vxorpd  %ymm5, %ymm5, %ymm5        /* accumulator B (4 doubles)  */
        vxorpd  %ymm6, %ymm6, %ymm6        /* tail accumulator (4 dbls)  */
        vxorpd  %ymm7, %ymm7, %ymm7        /* scalar tail accumulator    */

        movq    %rdi, %rax
        shrq    $3, %rax                   /* number of full 8-element blocks */
        jz      .Ltail                     /* n < 8: whole array is "tail"    */
        andq    $7, %rdi                   /* elements left for the tail code */

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rax
        jnz     .Lloop8

.Ltail:
        /* ---------- 4 elements ---------- */
        cmpq    $4, %rdi
        jb      .Lt2
        vmovupd (%rsi), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6        /* 256-bit add: ymm6 stays intact */
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

        /* ---------- 2 elements ---------- */
.Lt2:
        cmpq    $2, %rdi
        jb      .Lt1
        vmovupd (%rsi), %xmm0
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm1, %xmm0, %xmm0        /* VEX.128: ymm0 = [p0,p1,0,0]  */
        vaddpd  %ymm0, %ymm6, %ymm6        /* 256-bit add preserves lanes 2,3 */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi

        /* ---------- 1 element ---------- */
.Lt1:
        testq   %rdi, %rdi
        jz      .Lreduce
        vmovsd  (%rsi), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7        /* ymm7 only holds one live value */

        /* ---------- horizontal reduction ---------- */
.Lreduce:
        vaddpd  %ymm5, %ymm4, %ymm4        /* A + B             */
        vaddpd  %ymm6, %ymm4, %ymm4        /* + tail (4 lanes)  */
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm4, %xmm1, %xmm1        /* low 2 + high 2    */
        vunpckhpd %xmm1, %xmm1, %xmm0      /* [hi, hi]          */
        vaddsd  %xmm1, %xmm0, %xmm0        /* -> xmm0[0]        */
        vaddsd  %xmm7, %xmm0, %xmm0        /* + scalar tail     */

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
