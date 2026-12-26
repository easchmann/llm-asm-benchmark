    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# On entry: %rdi=n, %rsi=data, %rdx=nbins, %rcx=hist

    .p2align 4
histogram:
    movq    %rdi, %r10       # r10 = n
    movq    %rsi, %r11       # r11 = data
    movq    %rdx, %r12       # r12 = nbins
    movq    %rcx, %r13       # r13 = hist (base pointer)

    # Zero hist[0..nbins-1]
    movq    %r12, %rcx
    testq   %rcx, %rcx
    je      .Lzero_done

    movq    %r13, %rax

.Lzero_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lzero_loop

.Lzero_done:
    # Count
    testq   %r10, %r10
    je      .Ldone

    movq    %r11, %rax

.Lcount_loop:
    movq    (%rax), %rdx
    leaq    (%r13, %rdx, 8), %rcx
    lock    addq    $1, (%rcx)
    addq    $8, %rax
    decq    %r10
    jne     .Lcount_loop

.Ldone:
    ret

    .size histogram, .-histogram
