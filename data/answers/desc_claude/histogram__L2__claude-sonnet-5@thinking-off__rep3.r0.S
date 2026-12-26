# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # First, zero the hist array
    xor     %rax, %rax
    mov     %rdx, %r8          # r8 = nbins (save)
.zero_loop:
    cmp     %rax, %rdx
    jle     .zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .zero_loop
.zero_done:

    # Now accumulate counts
    xor     %r9, %r9           # r9 = index i
.count_loop:
    cmp     %r9, %rdi
    jle     .count_done
    mov     (%rsi,%r9,8), %rax  # rax = data[i]
    incq    (%rcx,%rax,8)
    inc     %r9
    jmp     .count_loop
.count_done:
    ret
