.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Clear histogram bins to zero */
    xorq    %r9, %r9            # r9 = 0 (constant zero)
    xorq    %rax, %rax          # rax = bin index b = 0
    testq   %rdx, %rdx          # nbins (rdx) >= 1 guaranteed, but keep check
    jle     .Lclear_done
.Lclear_loop:
    movq    %r9, (%rcx,%rax,8)  # hist[b] = 0
    incq    %rax                # b++
    cmpq    %rdx, %rax          # compare b with nbins
    jl      .Lclear_loop        # if b < nbins, continue
.Lclear_done:

    /* Accumulate histogram counts */
    xorq    %rax, %rax          # rax = data index i = 0
    testq   %rdi, %rdi          # n (rdi) >= 1 guaranteed
    jle     .Lcount_done
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    incq    %rax                # i++
    cmpq    %rdi, %rax          # compare i with n
    jl      .Lcount_loop        # if i < n, continue
.Lcount_done:

    ret
.size histogram, .-histogram
