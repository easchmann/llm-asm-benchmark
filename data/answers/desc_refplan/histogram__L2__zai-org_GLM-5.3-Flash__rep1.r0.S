# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
# Computes hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # ---- Loop 1: zero hist[0 .. nbins-1] ----
    xorq    %rax, %rax              # b = 0
.Lclear:
    cmpq    %rdx, %rax              # b < nbins ?
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    incq    %rax
    jmp     .Lclear
.Lclear_done:

    # ---- Loop 2: count occurrences ----
    xorq    %rax, %rax              # i = 0
.Lcount:
    cmpq    %rdi, %rax              # i < n ?
    jge     .Ldone
    movq    (%rsi,%rax,8), %r8      # r8 = data[i], guaranteed in [0, nbins-1]
    incq    (%rcx,%r8,8)            # hist[data[i]]++
    incq    %rax
    jmp     .Lcount
.Ldone:
    ret

    .size histogram, .-histogram
