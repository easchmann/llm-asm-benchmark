.text
.globl histogram
.type histogram, @function
histogram:
    /* Clear histogram bins: for b = 0; b < nbins; ++b  hist[b] = 0 */
    xorl    %eax, %eax            # b = 0
    testq   %rdx, %rdx            # nbins <= 0 ? (spec guarantees >=1)
    jle     .Lclear_done
.Lclear_loop:
    movq    $0, (%rcx,%rax,8)     # hist[b] = 0
    incq    %rax                  # ++b
    cmpq    %rdx, %rax            # b < nbins ?
    jb      .Lclear_loop          # unsigned compare
.Lclear_done:

    /* Count occurrences: for i = 0; i < n; ++i  ++hist[data[i]] */
    xorl    %eax, %eax            # i = 0
    testq   %rdi, %rdi            # n <= 0 ? (spec guarantees >=1)
    jle     .Lcount_done
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8    # r8 = data[i]
    incq    (%rcx,%r8,8)          # ++hist[r8]
    incq    %rax                  # ++i
    cmpq    %rdi, %rax            # i < n ?
    jb      .Lcount_loop          # unsigned compare
.Lcount_done:
    ret
.size histogram, .-histogram
