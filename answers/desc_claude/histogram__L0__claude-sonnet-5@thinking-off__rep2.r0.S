# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # Zero hist[0..nbins-1]
    xor     %rax, %rax
    cmp     $1, %rdx
    jl      .zero_done

.zero_loop:
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdx, %rax
    jl      .zero_loop

.zero_done:
    # Now loop over data[0..n-1], increment hist[data[i]]
    xor     %rax, %rax
    cmp     $1, %rdi
    jl      .done

.count_loop:
    movq    (%rsi,%rax,8), %r8     # r8 = data[i]
    incq    (%rcx,%r8,8)           # hist[data[i]]++
    inc     %rax
    cmp     %rdi, %rax
    jl      .count_loop

.done:
    ret
