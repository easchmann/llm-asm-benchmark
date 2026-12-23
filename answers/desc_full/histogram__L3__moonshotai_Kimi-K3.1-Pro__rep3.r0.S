    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Arguments:
       rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* Zero hist, using 32-byte stores where possible. */
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %rcx, %rax                  /* current output address */
    leaq    (%rcx,%rdx,8), %r8          /* end of hist */

    cmpq    $4, %rdx
    jb      .Lzero_tail

    movq    %rdx, %r9
    andq    $-4, %r9
    leaq    (%rcx,%r9,8), %r9           /* end of vectorized portion */

    .p2align 4
.Lzero_vector_loop:
    vmovdqu %ymm0, (%rax)
    addq    $32, %rax
    cmpq    %r9, %rax
    jne     .Lzero_vector_loop

.Lzero_tail:
    cmpq    %r8, %rax
    je      .Lzero_done
    movq    $0, (%rax)
    addq    $8, %rax
    jmp     .Lzero_tail

.Lzero_done:
    /* Count four elements per iteration.  Load all four bin indices
       before performing the read-modify-write operations. */
    movq    %rdi, %r8
    shrq    $2, %r8
    jz      .Lcount_tail_start

    .p2align 4
.Lcount_four:
    movq    0(%rsi), %rax
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    incq    (%rcx,%rax,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)

    addq    $32, %rsi
    decq    %r8
    jne     .Lcount_four

.Lcount_tail_start:
    andq    $3, %rdi
    jz      .Ldone

    .p2align 4
.Lcount_tail:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lcount_tail

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
