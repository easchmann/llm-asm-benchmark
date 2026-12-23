    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # ---- zero hist[0..nbins-1] ----
    xorl        %eax, %eax              # index
    movq        %rdx, %r8               # r8 = nbins
    cmpq        $4, %r8
    jb          .Lzero_tail

    pxor        %xmm0, %xmm0
    movq        %r8, %r9
    andq        $-4, %r9                # r9 = nbins & ~3
.Lzero_loop:
    movdqu      %xmm0, (%rcx,%rax,8)
    movdqu      %xmm0, 16(%rcx,%rax,8)
    addq        $4, %rax
    cmpq        %r9, %rax
    jb          .Lzero_loop

.Lzero_tail:
    cmpq        %r8, %rax
    jae         .Lcount
.Lzero_tail_loop:
    movq        $0, (%rcx,%rax,8)
    incq        %rax
    cmpq        %r8, %rax
    jb          .Lzero_tail_loop

    # ---- count ----
.Lcount:
    testq       %rdi, %rdi
    jle         .Ldone

    movq        %rdi, %r9
    andq        $-4, %r9                # unrolled count
    xorl        %rax, %rax
    testq       %r9, %r9
    je          .Lcount_tail

.Lcount_loop:
    movq        (%rsi,%rax,8), %r10
    movq        8(%rsi,%rax,8), %r11
    incq        (%rcx,%r10,8)
    movq        16(%rsi,%rax,8), %r10
    incq        (%rcx,%r11,8)
    movq        24(%rsi,%rax,8), %r11
    incq        (%rcx,%r10,8)
    incq        (%rcx,%r11,8)
    addq        $4, %rax
    cmpq        %r9, %rax
    jb          .Lcount_loop

.Lcount_tail:
    cmpq        %rdi, %rax
    jae         .Ldone
.Lcount_tail_loop:
    movq        (%rsi,%rax,8), %r10
    incq        (%rcx,%r10,8)
    incq        %rax
    cmpq        %rdi, %rax
    jb          .Lcount_tail_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
