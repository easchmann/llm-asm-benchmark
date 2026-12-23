/* call-id: 955333 */
/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */

    .text
    .globl histogram
    .type   histogram, @function
    .p2align 4
histogram:
    pushq   %rbx

    /* ---- phase 1: zero hist[0..nbins-1] ---- */
    vpxor   %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax                  /* index into hist */

    movq    %rdx, %r8
    subq    $16, %r8                    /* r8 = nbins - 16 */
    js      .Lz4_setup

    .p2align 4
.Lz16:
    vmovdqu %ymm0,   (%rcx,%rax,8)
    vmovdqu %ymm0, 32(%rcx,%rax,8)
    vmovdqu %ymm0, 64(%rcx,%rax,8)
    vmovdqu %ymm0, 96(%rcx,%rax,8)
    addq    $16, %rax
    cmpq    %r8, %rax
    jle     .Lz16

.Lz4_setup:
    movq    %rdx, %r8
    subq    $4, %r8                     /* r8 = nbins - 4 */
    cmpq    %r8, %rax
    jg      .Lz1

    .p2align 4
.Lz4:
    vmovdqu %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jle     .Lz4

    .p2align 4
.Lz1:
    cmpq    %rdx, %rax
    jae     .Lhist
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz1

    /* ---- phase 2: accumulate ---- */
    .p2align 4
.Lhist:
    xorq    %rax, %rax                  /* i */
    movq    %rdi, %r8
    andq    $-4, %r8                    /* n rounded down to multiple of 4 */
    testq   %r8, %r8
    jz      .Lh1

    .p2align 4
.Lh4:
    movq      (%rsi,%rax,8), %r9
    movq     8(%rsi,%rax,8), %r10
    movq    16(%rsi,%rax,8), %r11
    movq    24(%rsi,%rax,8), %rbx
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rbx,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lh4

    .p2align 4
.Lh1:
    cmpq    %rdi, %rax
    jae     .Ldone
    movq    (%rsi,%rax,8), %r9
    incq    (%rcx,%r9,8)
    incq    %rax
    jmp     .Lh1

.Ldone:
    vzeroupper
    popq    %rbx
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
