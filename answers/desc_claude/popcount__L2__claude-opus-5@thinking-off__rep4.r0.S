    .text
    .globl  popcount
    .type   popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64:
 *   rdi = n       (number of elements, >= 1)
 *   rsi = a       (input,  n x unsigned long)
 *   rdx = counts  (output, n x long)
 *
 * counts[i] = number of set bits in a[i]
 *
 * Vector path (AVX2), 4 or 16 qwords at a time:
 *   split each byte into its two nibbles, look up popcount(nibble) with
 *   vpshufb, add the two halves with vpaddb to get a per-byte popcount
 *   (each <= 8), then vpsadbw against zero horizontally sums the 8 bytes
 *   of every qword lane -- which is exactly the 64-bit popcount, already
 *   zero-extended into the qword.  Results are stored straight out.
 *
 * Scalar tail: classic SWAR popcount (the POPCNT instruction is outside
 * the permitted SSE2/AVX/AVX2 set, so it is not used).
 */

popcount:
    testq       %rdi, %rdi
    jle         .Ldone

    pushq       %r12

    xorl        %eax, %eax                  /* i = 0 */

    cmpq        $4, %rdi
    jl          .Lscalar_prep

    /* ---------- vector constants ---------- */
    vbroadcasti128 .Lnib_table(%rip), %ymm7 /* popcount LUT for nibbles 0..15 */

    vpcmpeqd    %ymm6, %ymm6, %ymm6         /* 0xffff.. */
    vpsrlw      $12, %ymm6, %ymm6           /* 0x000f per 16-bit word */
    vpsllw      $8, %ymm6, %ymm5            /* 0x0f00 per 16-bit word */
    vpor        %ymm5, %ymm6, %ymm6         /* 0x0f0f -> 0x0f in every byte */

    vpxor       %ymm8, %ymm8, %ymm8         /* zero operand for vpsadbw */

    /* ---------- main loop: 16 elements per iteration ---------- */
    movq        %rdi, %rcx
    andq        $-16, %rcx
    jz          .Lloop4_setup

.Lloop16:
    vmovdqu     (%rsi,%rax,8),   %ymm0
    vmovdqu     32(%rsi,%rax,8), %ymm1
    vmovdqu     64(%rsi,%rax,8), %ymm2
    vmovdqu     96(%rsi,%rax,8), %ymm3

    vpand       %ymm6, %ymm0, %ymm4         /* low nibbles  */
    vpsrlw      $4, %ymm0, %ymm5
    vpand       %ymm6, %ymm5, %ymm5         /* high nibbles */
    vpshufb     %ymm4, %ymm7, %ymm4
    vpshufb     %ymm5, %ymm7, %ymm5
    vpaddb      %ymm5, %ymm4, %ymm4         /* per-byte popcount */
    vpsadbw     %ymm8, %ymm4, %ymm0         /* per-qword popcount */

    vpand       %ymm6, %ymm1, %ymm4
    vpsrlw      $4, %ymm1, %ymm5
    vpand       %ymm6, %ymm5, %ymm5
    vpshufb     %ymm4, %ymm7, %ymm4
    vpshufb     %ymm5, %ymm7, %ymm5
    vpaddb      %ymm5, %ymm4, %ymm4
    vpsadbw     %ymm8, %ymm4, %ymm1

    vpand       %ymm6, %ymm2, %ymm4
    vpsrlw      $4, %ymm2, %ymm5
    vpand       %ymm6, %ymm5, %ymm5
    vpshufb     %ymm4, %ymm7, %ymm4
    vpshufb     %ymm5, %ymm7, %ymm5
    vpaddb      %ymm5, %ymm4, %ymm4
    vpsadbw     %ymm8, %ymm4, %ymm2

    vpand       %ymm6, %ymm3, %ymm4
    vpsrlw      $4, %ymm3, %ymm5
    vpand       %ymm6, %ymm5, %ymm5
    vpshufb     %ymm4, %ymm7, %ymm4
    vpshufb     %ymm5, %ymm7, %ymm5
    vpaddb      %ymm5, %ymm4, %ymm4
    vpsadbw     %ymm8, %ymm4, %ymm3

    vmovdqu     %ymm0, (%rdx,%rax,8)
    vmovdqu     %ymm1, 32(%rdx,%rax,8)
    vmovdqu     %ymm2, 64(%rdx,%rax,8)
    vmovdqu     %ymm3, 96(%rdx,%rax,8)

    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Lloop4_setup:
    /* ---------- remaining whole groups of 4 elements ---------- */
    movq        %rdi, %rcx
    andq        $-4, %rcx
    cmpq        %rcx, %rax
    jae         .Lvec_done

.Lloop4:
    vmovdqu     (%rsi,%rax,8), %ymm0
    vpand       %ymm6, %ymm0, %ymm4
    vpsrlw      $4, %ymm0, %ymm5
    vpand       %ymm6, %ymm5, %ymm5
    vpshufb     %ymm4, %ymm7, %ymm4
    vpshufb     %ymm5, %ymm7, %ymm5
    vpaddb      %ymm5, %ymm4, %ymm4
    vpsadbw     %ymm8, %ymm4, %ymm0
    vmovdqu     %ymm0, (%rdx,%rax,8)
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop4

.Lvec_done:
    vzeroupper

.Lscalar_prep:
    cmpq        %rdi, %rax
    jae         .Lepilogue

    movabsq     $0x5555555555555555, %r8
    movabsq     $0x3333333333333333, %r9
    movabsq     $0x0f0f0f0f0f0f0f0f, %r10
    movabsq     $0x0101010101010101, %r11

.Lscalar_loop:
    movq        (%rsi,%rax,8), %rcx

    /* x -= (x >> 1) & 0x5555555555555555 */
    movq        %rcx, %r12
    shrq        $1, %r12
    andq        %r8, %r12
    subq        %r12, %rcx

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movq        %rcx, %r12
    shrq        $2, %r12
    andq        %r9, %r12
    andq        %r9, %rcx
    addq        %r12, %rcx

    /* x = (x + (x >> 4)) & 0x0f0f... */
    movq        %rcx, %r12
    shrq        $4, %r12
    addq        %r12, %rcx
    andq        %r10, %rcx

    /* x = (x * 0x0101...) >> 56 */
    imulq       %r11, %rcx
    shrq        $56, %rcx

    movq        %rcx, (%rdx,%rax,8)

    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lscalar_loop

.Lepilogue:
    popq        %r12
.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .align 32
.Lnib_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
