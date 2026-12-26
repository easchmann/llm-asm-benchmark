/* prefix_sum(long n, const long *a, long *out)
 *
 * Computes the inclusive prefix sum:
 *     out[i] = a[0] + a[1] + ... + a[i]      for 0 <= i < n
 *
 * System V AMD64 calling convention:
 *     rdi = n, rsi = a, rdx = out
 *
 * Implementation: AVX2 main loop processing 4 elements per iteration
 * (in-vector scan + broadcast carry across iterations), followed by a
 * scalar tail.  All arithmetic wraps modulo 2^64, i.e. matches C long
 * overflow behavior on x86-64.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n rounded down to a multiple of 4 */

    vpxor   %xmm3, %xmm3, %xmm3     /* ymm3 = carry: running total broadcast to all lanes */
    vmovdqa .Lmask(%rip), %ymm2     /* ymm2 = lane mask: keep elements 2 and 3 only */

    xorl    %r8d, %r8d              /* i = 0 */
    cmpq    %rcx, %r8
    jae     .Ltail_start

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi,%r8,8), %ymm0     /* [a0 a1 | a2 a3] */
    vpslldq $8, %ymm0, %ymm1        /* [ 0 a0 |  0 a2]  (shift each 128-bit lane) */
    vpaddq  %ymm1, %ymm0, %ymm0     /* [a0 a0+a1 | a2 a2+a3] */
    vpermq  $0x55, %ymm0, %ymm1     /* broadcast element 1 (a0+a1) to all 4 lanes */
    vpand   %ymm2, %ymm1, %ymm1     /* [0 0 | a0+a1 a0+a1] */
    vpaddq  %ymm1, %ymm0, %ymm0     /* [a0  a0+a1  a0+a1+a2  a0+a1+a2+a3] */
    vpaddq  %ymm3, %ymm0, %ymm0     /* add carry-in from all previous blocks */
    vmovdqu %ymm0, (%rdx,%r8,8)
    vpermq  $0xff, %ymm0, %ymm3     /* new carry = broadcast block total (element 3) */
    addq    $4, %r8
    cmpq    %rcx, %r8
    jb      .Lvector_loop

.Ltail_start:
    /* Remaining (n & 3) elements; all carry lanes are equal, so the low
     * 64 bits of ymm3 hold the sum of everything processed so far
     * (zero if the vector loop never ran). */
    vmovq   %xmm3, %rax
    cmpq    %rdi, %r8
    jae     .Ldone
    .p2align 4
.Ltail_loop:
    addq    (%rsi,%r8,8), %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .p2align 5
.Lmask:
    .quad   0, 0, -1, -1

    .section .note.GNU-stack,"",@progbits
