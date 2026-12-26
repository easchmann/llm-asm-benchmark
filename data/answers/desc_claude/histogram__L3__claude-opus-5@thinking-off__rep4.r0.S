    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    # ---- zero the hist array ----
    xorl    %eax, %eax
    movq    %rdx, %r8               # r8 = nbins (remaining count)
    movq    %rcx, %r9               # r9 = cursor into hist

.Lzero_head:
    testq   $31, %r9                # align cursor to 32 bytes
    je      .Lzero_aligned
    testq   %r8, %r8
    je      .Lzero_done
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     .Lzero_head

.Lzero_aligned:
    cmpq    $4, %r8
    jb      .Lzero_tail
    vpxor   %xmm0, %xmm0, %xmm0
.Lzero_loop:
    vmovdqa %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lzero_loop
    vzeroupper

.Lzero_tail:
    testq   %r8, %r8
    je      .Lzero_done
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     .Lzero_tail

.Lzero_done:
    # ---- accumulate ----
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8               # r8 = remaining elements
    xorl    %r9d, %r9d              # r9 = index

    # main loop: process 4 elements per iteration (scalar, independent)
    cmpq    $4, %r8
    jb      .Lacc_tail

.Lacc_loop4:
    movq    (%rsi,%r9,8), %rax
    movq    8(%rsi,%r9,8), %r10
    movq    16(%rsi,%r9,8), %r11
    movq    24(%rsi,%r9,8), %rdx
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdx,8)
    addq    $4, %r9
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lacc_loop4

.Lacc_tail:
    testq   %r8, %r8
    je      .Ldone
.Lacc_tail_loop:
    movq    (%rsi,%r9,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r9
    decq    %r8
    jne     .Lacc_tail_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
