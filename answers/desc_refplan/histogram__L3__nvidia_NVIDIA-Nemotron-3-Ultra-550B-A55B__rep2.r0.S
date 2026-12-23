.text
.globl histogram
.type histogram, @function

histogram:
    /* Clear histogram bins: hist[0..nbins-1] = 0 */
    xor     %rax, %rax                # bin index = 0
    test    %rdx, %rdx                # nbins (guaranteed >= 1)
    jle     .Lclear_done              # defensive, not strictly needed
.Lclear_loop:
    movq    $0, (%rcx,%rax,8)         # hist[rax] = 0
    inc     %rax
    cmp     %rdx, %rax
    jl      .Lclear_loop
.Lclear_done:

    /* Count occurrences */
    xor     %rax, %rax                # data index i = 0
    test    %rdi, %rdi                # n (guaranteed >= 1)
    jle     .Lcount_done
.Lcount_loop:
    movq    (%rsi,%rax,8), %r8        # r8 = data[i]
    incq    (%rcx,%r8,8)              # hist[r8]++
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lcount_loop
.Lcount_done:

    ret

.size histogram, .-histogram
