/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Main loop: AVX2, 4 elements per iteration, using the SWAR bit-count
 * method. The per-byte counts are summed with vpsadbw against zero.
 * Tail (0..3 elements): the same algorithm in scalar 64-bit code.
 */

    .text
    .globl  popcount
    .type   popcount, @function

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Vector constants */
    movabs  $0x5555555555555555, %rax
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2           /* ymm2 = 0x5555... (m1) */

    movabs  $0x3333333333333333, %rax
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3           /* ymm3 = 0x3333... (m2) */

    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    vmovq   %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4           /* ymm4 = 0x0f0f... (m4) */

    vpxor   %ymm5, %ymm5, %ymm5         /* ymm5 = 0 */

    xorl    %ecx, %ecx                  /* i = 0 */

    /* ---- Vector loop: 4 elements at a time ---- */
.Lvec_loop:
    leaq    4(%rcx), %rax
    cmpq    %rdi, %rax
    jg      .Ltail_check                /* if i+4 > n, go to scalar tail */

    vmovdqu (%rsi,%rcx,8), %ymm0

    /* x = x - ((x >> 1) & m1) */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm2, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* x = (x & m2) + ((x >> 2) & m2) */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpand   %ymm3, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    /* x = (x + (x >> 4)) & m4 : per-byte counts */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm4, %ymm0, %ymm0

    /* Sum the 8 bytes of each qword into the low 16 bits (0..64) */
    vpsadbw %ymm5, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvec_loop

    /* ---- Scalar tail: remaining 0..3 elements ---- */
.Ltail_check:
    cmpq    %rdi, %rcx
    jge     .Ltail_done

.Ltail_loop:
    movq    (%rsi,%rcx,8), %rax         /* x */

    /* x = x - ((x >> 1) & m1) */
    movq    %rax, %r8
    shrq    $1, %r8
    movabs  $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rax

    /* x = (x & m2) + ((x >> 2) & m2) */
    movabs  $0x3333333333333333, %r9
    movq    %rax, %r8
    andq    %r9, %rax
    shrq    $2, %r8
    andq    %r9, %r8
    addq    %r8, %rax

    /* x = (x + (x >> 4)) & m4 */
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movabs  $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %rax

    /* Multiply by 0x0101...01 to sum bytes into the top byte */
    movabs  $0x0101010101010101, %r9
    imulq   %r9, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail_loop

.Ltail_done:
    vzeroupper

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
