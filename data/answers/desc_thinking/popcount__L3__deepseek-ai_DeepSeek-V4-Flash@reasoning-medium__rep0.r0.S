/* popcount.S - x86-64 AVX2 implementation of popcount function */

    .text
    .globl popcount
popcount:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = a (const unsigned long *)
     *   %rdx = counts (long *)
     */
    movq    %rdi, %rcx          /* rcx = remaining count = n */
    xorl    %eax, %eax          /* i = 0 */

    testq   %rcx, %rcx
    jz      .Ldone              /* n==0 should not happen but handle it */

    /* Load AVX2 constants once */
    vmovdqa mask_5555(%rip), %ymm2
    vmovdqa mask_3333(%rip), %ymm3
    vmovdqa mask_0f0f(%rip), %ymm4
    vmovdqa mask_lowbyte(%rip), %ymm5

    /* Process 4 elements at a time if possible */
    cmpq    $4, %rcx
    jb      .Lremainder

.Lloop4:
    /* Load 4 unsigned longs (256 bits) */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* ---- 64-bit SWAR popcount for each lane ---- */
    /* x = x - ((x>>1) & 0x5555...) */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm2, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* x = (x & 0x3333...) + ((x>>2) & 0x3333...) */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpand   %ymm3, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    /* x = (x + (x>>4)) & 0x0f0f... */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm4, %ymm0, %ymm0

    /* Sum bytes within each 64-bit lane */
    vpsrlq  $8, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsrlq  $16, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0

    /* Keep only low byte of each 64-bit lane */
    vpand   %ymm5, %ymm0, %ymm0

    /* Store 4 results */
    vmovdqu %ymm0, (%rdx,%rax,8)

    subq    $4, %rcx
    addq    $4, %rax
    cmpq    $4, %rcx
    jae     .Lloop4

.Lremainder:
    testq   %rcx, %rcx
    jz      .Ldone

    /* Scalar loop for remaining 1..3 elements */
.Lloop_scalar:
    movq    (%rsi,%rax,8), %r8

    /* --- Scalar SWAR popcount --- */
    /* x = x - ((x>>1) & 0x5555...) */
    movq    %r8, %r9
    shrq    $1, %r9
    movabs  $0x5555555555555555, %r10
    andq    %r9, %r10
    subq    %r10, %r8

    /* x = (x & 0x3333...) + ((x>>2) & 0x3333...) */
    movq    %r8, %r9
    shrq    $2, %r9
    movabs  $0x3333333333333333, %r10
    andq    %r9, %r10
    movabs  $0x3333333333333333, %r9
    andq    %r8, %r9
    addq    %r9, %r10
    movq    %r10, %r8

    /* x = (x + (x>>4)) & 0x0f0f... */
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    /* x = x + (x>>8) + (x>>16) + (x>>32) */
    movq    %r8, %r9
    shrq    $8, %r9
    addq    %r9, %r8
    movq    %r8, %r9
    shrq    $16, %r9
    addq    %r9, %r8
    movq    %r8, %r9
    shrq    $32, %r9
    addq    %r9, %r8

    /* result = x & 0x7f */
    andq    $0x7f, %r8
    movq    %r8, (%rdx,%rax,8)

    incq    %rax
    decq    %rcx
    jnz     .Lloop_scalar

.Ldone:
    ret

    /* --- Read-only constants --- */
    .section .rodata
    .balign 32
mask_5555:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
mask_3333:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
mask_0f0f:
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
mask_lowbyte:
    .quad   0x00000000000000ff
    .quad   0x00000000000000ff
    .quad   0x00000000000000ff
    .quad   0x00000000000000ff

    .section .note.GNU-stack,"",@progbits
