/* dot.s
 *
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64:  n -> rdi,  x -> rsi,  y -> rdx,  result -> xmm0
 *
 * Vectorized dot product:
 *   - main loop: 16 doubles per iteration (4 x 256-bit), 4 independent
 *     accumulators so that the multiply/add chains can be pipelined,
 *   - tail: 8 / 4 / 2 / 1 doubles,
 *   - final horizontal reduction.
 *
 * Only VEX-encoded SSE2/AVX instructions are used (no AVX-512, no FMA),
 * no other function is called and no callee-saved registers are touched.
 * All loads stay strictly inside the given arrays; unaligned accesses are
 * used throughout so that no alignment is required.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* ---- accumulators ---------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0          /* main accumulator 0    */
        vxorpd  %ymm1, %ymm1, %ymm1          /* main accumulator 1    */
        vxorpd  %ymm2, %ymm2, %ymm2          /* main accumulator 2    */
        vxorpd  %ymm3, %ymm3, %ymm3          /* main accumulator 3    */
        vxorpd  %ymm12, %ymm12, %ymm12       /* tail accumulator (8)  */
        vxorpd  %xmm13, %xmm13, %xmm13       /* tail accumulator(4/2/1)*/

        /* ---- number of elements in the 8-wide main loop ---------- */
        movq    %rdi, %r8
        andq    $-16, %r8                    /* n & ~15               */
        xorl    %eax, %eax                   /* i = 0                 */
        testq   %r8, %r8
        jz      .Ltail

        /* ---- main loop: 16 doubles per iteration ----------------- */
        .p2align 4
.Lloop16:
        vmovupd (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 64(%rsi,%rax,8), %ymm6
        vmovupd 96(%rsi,%rax,8), %ymm7

        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
        vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
        vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        cmpq    %r8, %rax
        jb      .Lloop16

        /* ---- tail: fewer than 16 elements ------------------------ */
.Ltail:
        movq    %rdi, %r9
        subq    %rax, %r9                    /* remaining elements    */

        cmpq    $8, %r9
        jb      .Ltail4
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm12, %ymm12
        addq    $8, %rax
        subq    $8, %r9

.Ltail4:
        cmpq    $4, %r9
        jb      .Ltail2
        vmovupd (%rsi,%rax,8), %xmm4
        vmulpd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddpd  %xmm4, %xmm13, %xmm13
        addq    $4, %rax
        subq    $4, %r9

.Ltail2:
        cmpq    $2, %r9
        jb      .Ltail1
        vmovupd (%rsi,%rax,8), %xmm4
        vmulpd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddpd  %xmm4, %xmm13, %xmm13
        addq    $2, %rax
        subq    $2, %r9

.Ltail1:
        testq   %r9, %r9
        jz      .Lreduce
        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm13, %xmm13

        /* ---- horizontal reduction -------------------------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm12, %ymm0, %ymm0         /* fold 8-wide tail      */

        vextractf128 $1, %ymm0, %xmm1        /* high 128 bits         */
        vaddpd  %xmm1, %xmm0, %xmm0          /* 4 lanes -> 2 lanes    */
        vaddpd  %xmm13, %xmm0, %xmm0         /* fold small tail       */

        vunpckhpd %xmm0, %xmm0, %xmm1        /* xmm1[0] = xmm0[1]     */
        vaddsd  %xmm1, %xmm0, %xmm0          /* xmm0[0] = total sum   */
        ret

        .size   dot, .-dot

        .section        .note.GNU-stack,"",@progbits
