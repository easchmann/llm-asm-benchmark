    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # ---- Pass 1: clear hist (nbins qwords) ----
    # rax = bin index, rdx = nbins, rcx = hist
    xor     %rax, %rax
.Lclear_loop:
    cmp     %rdx, %rax
    jae     .Lclear_done            # b >= nbins -> done
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    inc     %rax
    jmp     .Lclear_loop
.Lclear_done:

    # ---- Pass 2: count occurrences ----
    # rax = element index, rdi = n, rsi = data, rcx = hist, r8 = data[i]
    xor     %rax, %rax
.Lcount_loop:
    cmp     %rdi, %rax
    jae     .Ldone                  # i >= n -> done
    mov     (%rsi,%rax,8), %r8      # r8 = data[i], 0 <= r8 < nbins
    incq    (%rcx,%r8,8)            # hist[data[i]]++
    inc     %rax
    jmp     .Lcount_loop
.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
