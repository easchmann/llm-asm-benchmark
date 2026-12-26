# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.text
histogram:
    # zero hist[0..nbins-1]
    xor     %rax, %rax
.zero_loop:
    cmp     %rdx, %rax
    jge     .zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .zero_loop
.zero_done:

    xor     %rax, %rax          # index into data
.count_loop:
    cmp     %rdi, %rax
    jge     .done
    movq    (%rsi,%rax,8), %r8  # value = data[i]
    incq    (%rcx,%r8,8)        # hist[value]++
    inc     %rax
    jmp     .count_loop

.done:
    ret
