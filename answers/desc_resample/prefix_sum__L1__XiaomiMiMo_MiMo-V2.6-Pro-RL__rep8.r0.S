/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   %rdi = n   %rsi = a   %rdx = out
 *
 * Uses AVX2 to compute the exclusive-carry style prefix sum:
 *   - 8 elements per iteration using two ymm registers,
 *   - one 4 element block to finish off the 4..7 remainder,
 *   - 1..3 leftover elements handled one at a time.
 *
 * The running total is kept in %ymm8 with *all four* 64-bit lanes set to the
 * same value (a broadcast carry), so it can be added to a block with a single
 * vpaddq.  All loads/stores are unaligned (vmovdqu); no stack is used.
 *
 * Per-block prefix sum of 4 int64 lanes:
 *      l = [e0,e1,e2,e3]
 *      s = vpslldq(l,8)          = [ 0,e0, 0,e2]
 *      p = l + s                 = [e0,e0+e1,e2,e2+e3]
 *      t = vpermq(p,0x55)        = [e0+e1, e0+e1, e0+e1, e0+e1]
 *      u = vperm2i128(t,t,0x28)  = [0, 0, e0+e1, e0+e1]
 *      p = p + u                 = [e0, e0+e1, e0+e1+e2, e0+e1+e2+e3]
 * The last lane of p is then broadcast (vpermq 0xFF) to form the carry for the
 * following block / iteration.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 5
prefix_sum:
        vpxor   %ymm8, %ymm8, %ymm8          /* carry = 0 in every lane   */

        cmpq    $8, %rdi
        jb      .Lless8

        .p2align 5
.Lloop8:
        vmovdqu (%rsi), %ymm0                 /* a[i+0..i+3]              */
        vmovdqu 32(%rsi), %ymm1               /* a[i+4..i+7]              */

        /* ---- first block ---- */
        vpaddq  %ymm8, %ymm0, %ymm0           /* add running total        */
        vpslldq $8, %ymm0, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm2
        vperm2i128 $0x28, %ymm2, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0           /* out[i+0..i+3]            */

        /* ---- second block ---- */
        vpermq  $0xFF, %ymm0, %ymm8           /* total after first block  */
        vpaddq  %ymm8, %ymm1, %ymm1
        vpslldq $8, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vpermq  $0x55, %ymm1, %ymm2
        vperm2i128 $0x28, %ymm2, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1           /* out[i+4..i+7]            */

        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)

        vpermq  $0xFF, %ymm1, %ymm8           /* carry for next iteration */

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

.Lless8:
        cmpq    $4, %rdi
        jb      .Ltail

        /* ---- one 4 element block ---- */
        vmovdqu (%rsi), %ymm0
        vpaddq  %ymm8, %ymm0, %ymm0
        vpslldq $8, %ymm0, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0
        vpermq  $0x55, %ymm0, %ymm2
        vperm2i128 $0x28, %ymm2, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx)
        vpermq  $0xFF, %ymm0, %ymm8

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

        /* ---- remaining 0..3 elements (also used for n < 4) ---- */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
.Ltail_loop:
        vmovq   (%rsi), %xmm0                 /* load a[i] (64 bits)      */
        vpermq  $0x00, %ymm0, %ymm0           /* broadcast a[i]           */
        vpaddq  %ymm0, %ymm8, %ymm8           /* new total in all lanes    */
        vmovq   %xmm8, (%rdx)                 /* out[i] = total (64 bits) */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
