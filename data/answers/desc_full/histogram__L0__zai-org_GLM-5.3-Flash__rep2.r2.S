# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # Save the arguments that rep stosq will clobber (rdi, rcx)
    movq    %rdi, %r9           # r9 = n
    movq    %rcx, %r8           # r8 = hist

    # First pass: zero hist[0 .. nbins-1]
    movq    %rdx, %rcx          # rcx = nbins  (element count for rep stosq)
    movq    %r8, %rdi           # rdi = hist   (destination pointer)
    xorl    %eax, %eax
    rep stosq                   # zeroes rcx quadwords at hist; clobbers rdi, rcx

    # Second pass: count occurrences
    leaq    (%rsi,%r9,8), %r10  # r10 = one-past-end of data
.Lcount_loop:
    cmpq    %r10, %rsi
    jae     .Ldone
    movq    (%rsi), %rax        # rax = data[i]  (0 <= rax < nbins)
    incq    (%r8,%rax,8)        # hist[data[i]]++
    addq    $8, %rsi
    jmp     .Lcount_loop
.Ldone:
    ret
    .size histogram, .-histogram
