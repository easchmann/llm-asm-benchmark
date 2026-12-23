# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
# Computes hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # ------- Loop 1: zero hist[0 .. nbins-1] -------
    # rax = bin index, uses a zero constant held in r9
    xor     %r9d, %r9d          # r9 = 0 (the value to store)
    xor     %eax, %eax          # rax = 0 (bin index)
.Lclear:
    cmp     %rdx, %rax          # while (b < nbins)
    jge     .Lclear_done
    mov     %r9, (%rcx,%rax,8)  # hist[b] = 0
    inc     %rax
    jmp     .Lclear
.Lclear_done:

    # ------- Loop 2: count occurrences -------
    # rax = data index, r8 = current data value
    xor     %eax, %eax          # rax = 0 (index i)
.Lcount:
    cmp     %rdi, %rax          # while (i < n)
    jge     .Ldone
    mov     (%rsi,%rax,8), %r8  # r8 = data[i]
    incq    (%rcx,%r8,8)        # hist[data[i]]++
    inc     %rax
    jmp     .Lcount
.Ldone:
    ret
    .size   histogram, .-histogram
