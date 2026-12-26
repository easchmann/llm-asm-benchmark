    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # ---- zero the hist array ----
    xorl    %eax, %eax
    movq    %rdx, %r8          # r8 = remaining bins
    movq    %rcx, %r9          # r9 = cursor into hist
    cmpq    $4, %r8
    jb      .Lzero_tail

    pxor    %xmm0, %xmm0
.Lzero_loop:
    movups  %xmm0, (%r9)
    movups  %xmm0, 16(%r9)
    addq    $32, %r9
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lzero_loop

.Lzero_tail:
    testq   %r8, %r8
    je      .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jne     .Lzero_tail_loop
.Lzero_done:

    # ---- accumulate ----
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8          # r8 = remaining elements
    xorl    %r9d, %r9d         # r9 = index into data

    cmpq    $4, %r8
    jb      .Lacc_tail

.Lacc_loop4:
    movq    (%rsi,%r9,8), %rax
    movq    8(%rsi,%r9,8), %r10
    movq    16(%rsi,%r9,8), %r11
    movq    24(%rsi,%r9,8), %rdi

    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rdi,8)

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
