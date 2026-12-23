    .text
    .globl popcount
    .type  popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $4, %rdi
    jb      .Ltail_setup

    /* ---- AVX2 path: 4 qwords per iteration ---- */
    vmovdqa .Lnib_mask(%rip), %ymm5     /* 0x0f per byte */
    vmovdqa .Lnib_tab(%rip),  %ymm6     /* popcount of each nibble value */
    vpxor   %xmm7, %xmm7, %xmm7         /* zero */

    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = number of vectorized elements */
    xorq    %rax, %rax                  /* index */

.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0        /* 4 x u64 */

    vpand   %ymm0, %ymm5, %ymm1         /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm2, %ymm5, %ymm2         /* high nibbles */

    vpshufb %ymm1, %ymm6, %ymm1         /* per-byte popcount of low nibbles  */
    vpshufb %ymm2, %ymm6, %ymm2         /* per-byte popcount of high nibbles */
    vpaddb  %ymm2, %ymm1, %ymm1         /* per-byte popcounts, max 8 each    */

    vpsadbw %ymm7, %ymm1, %ymm1         /* sum bytes within each qword */

    vmovdqu %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    vzeroupper

    subq    %rcx, %rdi                  /* remaining count */
    leaq    (%rsi,%rcx,8), %rsi
    leaq    (%rdx,%rcx,8), %rdx
    testq   %rdi, %rdi
    jz      .Ldone

.Ltail_setup:
    /* ---- scalar SWAR tail (1..3 elements, or n < 4) ---- */
    movq    $0x5555555555555555, %r8
    movq    $0x3333333333333333, %r9
    movq    $0x0f0f0f0f0f0f0f0f, %r10
    movq    $0x0101010101010101, %r11

.Ltail_loop:
    movq    (%rsi), %rax

    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax                  /* pairs */

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax                  /* nibbles */

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax                  /* bytes */

    imulq   %r11, %rax
    shrq    $56, %rax                   /* sum of bytes */

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .align 32
.Lnib_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lnib_tab:
    /* popcount(0..15) repeated for each 16-byte lane */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
