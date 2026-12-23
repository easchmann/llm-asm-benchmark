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
    movq    %rdx, %r8          # r8 = nbins
    testq   %r8, %r8
    jle     .Lzero_done

    movq    %r8, %r9
    andq    $-4, %r9           # r9 = nbins rounded down to multiple of 4
    xorq    %r10, %r10
    cmpq    $0, %r9
    je      .Lzero_tail
    pxor    %xmm0, %xmm0
.Lzero_loop:
    movdqu  %xmm0, (%rcx,%r10,8)
    movdqu  %xmm0, 16(%rcx,%r10,8)
    addq    $4, %r10
    cmpq    %r9, %r10
    jb      .Lzero_loop
.Lzero_tail:
    cmpq    %r8, %r10
    jae     .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%rcx,%r10,8)
    incq    %r10
    cmpq    %r8, %r10
    jb      .Lzero_tail_loop
.Lzero_done:

    # ---- main counting loop ----
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r9
    andq    $-4, %r9           # number of elements handled by unrolled loop
    xorq    %r10, %r10
    cmpq    $0, %r9
    je      .Lmain_tail

.Lmain_loop:
    movq    (%rsi,%r10,8), %rax
    movq    8(%rsi,%r10,8), %r11
    incq    (%rcx,%rax,8)
    movq    16(%rsi,%r10,8), %rax
    incq    (%rcx,%r11,8)
    movq    24(%rsi,%r10,8), %r11
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r11,8)
    addq    $4, %r10
    cmpq    %r9, %r10
    jb      .Lmain_loop

.Lmain_tail:
    cmpq    %rdi, %r10
    jae     .Ldone
.Lmain_tail_loop:
    movq    (%rsi,%r10,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lmain_tail_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
