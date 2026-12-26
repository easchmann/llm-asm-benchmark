/* call-id: 348089 */
/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64: rdi = n, rsi = a, rdx = counts.
 * counts[i] = popcount(a[i]) for every i in [0, n).
 *
 * AVX2 body: nibble-LUT popcount via vpshufb, then vpsadbw to sum the eight
 * byte counts inside each qword lane. Unrolled to 8 elements, then a
 * 4-element step. The last 1..3 elements (and all elements when n < 4) use a
 * scalar SWAR popcount, so POPCNT is never needed. No AVX-512, no calls.
 *
 * n is saved in r8 because rdi is reused as a scratch register in the tail.
 */

    .section .rodata
    .p2align 5
.Lnib_table:
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .p2align 5
.Llow_mask:
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    movq    %rdi, %r8                   /* r8 = n (kept for the whole body) */
    testq   %r8, %r8
    jle     .Ldone

    xorl    %eax, %eax                  /* rax = i = 0 */

    cmpq    $4, %r8
    jb      .Lscalar_setup

    vmovdqa .Lnib_table(%rip), %ymm3
    vmovdqa .Llow_mask(%rip), %ymm4
    vpxor   %xmm5, %xmm5, %xmm5

    movq    %r8, %r9
    andq    $-8, %r9                    /* r9 = n & ~7 */
    jz      .Lvec4_setup

    .p2align 4
.Lvec8:
    vmovdqu (%rsi,%rax,8), %ymm0
    vmovdqu 32(%rsi,%rax,8), %ymm6

    vpand   %ymm4, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2
    vpshufb %ymm1, %ymm3, %ymm1
    vpshufb %ymm2, %ymm3, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1

    vpand   %ymm4, %ymm6, %ymm7
    vpsrlw  $4, %ymm6, %ymm6
    vpand   %ymm4, %ymm6, %ymm6
    vpshufb %ymm7, %ymm3, %ymm7
    vpshufb %ymm6, %ymm3, %ymm6
    vpaddb  %ymm6, %ymm7, %ymm7
    vpsadbw %ymm5, %ymm7, %ymm7

    vmovdqu %ymm1, (%rdx,%rax,8)
    vmovdqu %ymm7, 32(%rdx,%rax,8)

    addq    $8, %rax
    cmpq    %r9, %rax
    jb      .Lvec8

.Lvec4_setup:
    movq    %r8, %r9
    andq    $-4, %r9                    /* r9 = n & ~3 */
    cmpq    %r9, %rax
    jae     .Lvec_exit

    .p2align 4
.Lvec4:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpand   %ymm4, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2
    vpshufb %ymm1, %ymm3, %ymm1
    vpshufb %ymm2, %ymm3, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1
    vmovdqu %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jb      .Lvec4

.Lvec_exit:
    vzeroupper
    cmpq    %r8, %rax
    jae     .Ldone

/* ---------------- scalar SWAR tail (1..3 elements) ---------------- */
.Lscalar_setup:
    movabsq $0x5555555555555555, %r9     /* m1  */
    movabsq $0x3333333333333333, %r10    /* m2  */
    movabsq $0x0f0f0f0f0f0f0f0f, %r11    /* m4  */

    .p2align 4
.Lscalar_loop:
    movq    (%rsi,%rax,8), %rcx          /* x */

    /* x = x - ((x >> 1) & m1) */
    movq    %rcx, %rdi
    shrq    $1, %rdi
    andq    %r9, %rdi
    subq    %rdi, %rcx

    /* x = (x & m2) + ((x >> 2) & m2) */
    movq    %rcx, %rdi
    shrq    $2, %rdi
    andq    %r10, %rdi
    andq    %r10, %rcx
    addq    %rdi, %rcx

    /* x = (x + (x >> 4)) & m4 */
    movq    %rcx, %rdi
    shrq    $4, %rdi
    addq    %rdi, %rcx
    andq    %r11, %rcx

    /* x = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %rdi
    imulq   %rdi, %rcx
    shrq    $56, %rcx

    movq    %rcx, (%rdx,%rax,8)

    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size   popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
