    .text
    .globl popcount
    .type popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Uses the SWAR popcount algorithm:
 *   x -= (x >> 1) & 0x5555555555555555
 *   x  = (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *   x  = (x + (x >> 4)) & 0x0f0f...
 *   x  = (x * 0x0101010101010101) >> 56
 *
 * The AVX2 path replaces the final multiply with a byte-sum via vpsadbw.
 */
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %ecx, %ecx                  /* i = 0 */

    /* Need at least 4 elements for the AVX2 body. */
    cmpq    $4, %rdi
    jb      .Lscalar_setup

    /* Build the AVX2 constants. */
    movq    $0x5555555555555555, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm4           /* ymm4 = 0x5555... */
    movq    $0x3333333333333333, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm5           /* ymm5 = 0x3333... */
    movq    $0x0f0f0f0f0f0f0f0f, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm6           /* ymm6 = 0x0f0f... */
    vpxor   %ymm7, %ymm7, %ymm7         /* ymm7 = 0 */

    movq    %rdi, %r8
    andq    $-4, %r8                    /* r8 = n rounded down to multiple of 4 */

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0        /* x */

    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0         /* x -= (x>>1) & 0x5555... */

    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0         /* x = (x&0x3333)+((x>>2)&0x3333) */

    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm6, %ymm0, %ymm0         /* x = (x + (x>>4)) & 0x0f0f... */

    vpsadbw %ymm7, %ymm0, %ymm0         /* sum bytes within each qword */

    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

    vzeroupper
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_setup:
    movq    $0x5555555555555555, %r9
    movq    $0x3333333333333333, %r10
    movq    $0x0f0f0f0f0f0f0f0f, %r11

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax                   /* x -= (x>>1) & 0x5555... */

    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %r8
    andq    %r10, %rax
    addq    %r8, %rax                   /* x = (x&0x3333)+((x>>2)&0x3333) */

    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax                  /* x = (x + (x>>4)) & 0x0f0f... */

    movq    $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax                   /* sum of bytes */

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
