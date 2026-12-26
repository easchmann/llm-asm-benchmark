# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # save arguments across rep stosq (which clobbers rdi, rcx)
    movq    %rdi, %r9           # r9 = n
    movq    %rcx, %r8           # r8 = hist

    # First pass: zero hist[0 .. nbins-1]
    # rdi still holds hist, set count = nbins
    movq    %rdx, %rcx
    xorl    %eax, %eax
    rep stosq                   # zero nbins longs; rdi and rcx clobbered

    # Second pass: count occurrences
    xorl    %ecx, %ecx          # i = 0 (loop actually driven by pointer)
    leaq    (%rsi,%r9,8), %r10  # r10 = one-past-end of data
.Lcount_loop:
    cmpq    %r10, %rsi
    jae     .Ldone
    movq    (%rsi), %rax        # rax = data[i]
    incq    (%r8,%rax,8)        # hist[data[i]]++
    addq    $8, %rsi
    incq    %rcx                # i++
    jmp     .Lcount_loop
.Ldone:
    ret
    .size histogram, .-histogram
