# histogram: void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Clear the hist array: hist[b] = 0 for b in [0, nbins)
    movl    $0, %eax            # counter = 0
    leaq    0(%rcx), %r8        # r8 = hist base (we'll use rcx + 8*eax)

    # Loop 1: zero out hist[0..nbins-1]
    testq   %rdx, %rdx
    jle     .Lclear_done

.Lclear_loop:
    movq    $0, 0(%rcx,%rax,8)
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lclear_loop

.Lclear_done:

    # Loop 2: count frequencies
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax          # i = 0

.Lcount_loop:
    movq    0(%rsi,%rax,8), %r8 # r8 = data[i]
    incq    0(%rcx,%r8,8)       # hist[data[i]]++
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop

.Ldone:
    ret
    .size histogram, .-histogram
