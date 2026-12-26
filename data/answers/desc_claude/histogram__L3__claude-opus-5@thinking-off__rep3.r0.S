    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # ---- zero hist[0..nbins-1] ----
    xorl    %eax, %eax
    movq    %rdx, %r8               # r8 = nbins (remaining)
    movq    %rcx, %r9               # r9 = cursor into hist

    cmpq    $4, %r8
    jb      .Lzero_tail

    # vector zero of 4 longs (32 bytes) at a time using SSE2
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

    movq    %rdi, %r8               # r8 = remaining elements
    movq    %rsi, %r9               # r9 = data cursor

    cmpq    $4, %r8
    jb      .Lacc_tail

.Lacc_loop4:
    movq    (%r9), %rax
    movq    8(%r9), %r10
    movq    16(%r9), %r11
    movq    24(%r9), %rsi

    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%rsi,8)

    addq    $32, %r9
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lacc_loop4

.Lacc_tail:
    testq   %r8, %r8
    je      .Ldone
.Lacc_tail_loop:
    movq    (%r9), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %r9
    decq    %r8
    jne     .Lacc_tail_loop

.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
