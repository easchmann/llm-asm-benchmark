# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Zero hist[0..nbins-1], then for each data[i], increment hist[data[i]].

.globl histogram
.type histogram,@function

histogram:
    # Zero out hist array first.
    xor     %rax, %rax
.zero_loop:
    cmp     %rdx, %rax
    jge     .zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .zero_loop
.zero_done:

    # Now loop over data, incrementing hist[data[i]].
    xor     %rax, %rax          # i = 0
.count_loop:
    cmp     %rdi, %rax
    jge     .count_done
    movq    (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)
    inc     %rax
    jmp     .count_loop
.count_done:
    ret

.size histogram, .-histogram
