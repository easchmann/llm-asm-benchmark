    .text
    .globl histogram
    .type histogram,@function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n
# rsi = data
# rdx = nbins
# rcx = hist

histogram:
    # ---- zero out hist[0..nbins-1] ----
    xor     %rax, %rax          # rax = index
.zero_loop:
    cmp     %rdx, %rax
    jge     .zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .zero_loop
.zero_done:

    # ---- accumulate histogram ----
    xor     %rax, %rax          # rax = index into data
.count_loop:
    cmp     %rdi, %rax
    jge     .count_done
    mov     (%rsi,%rax,8), %r9  # r9 = data[i]
    incq    (%rcx,%r9,8)        # hist[data[i]]++
    inc     %rax
    jmp     .count_loop
.count_done:

    ret

    .size histogram, .-histogram
