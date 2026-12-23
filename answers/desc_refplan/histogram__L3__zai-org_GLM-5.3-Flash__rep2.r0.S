# void histogram(long n, const long *data, long nbins, long *hist)
# System V: n in rdi, data in rsi, nbins in rdx, hist in rcx

    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # rax = bin index, r8 = current data value
    xor     %rax, %rax                  # b = 0
.Lclear:
    cmp     %rdx, %rax                  # b < nbins ?
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)           # hist[b] = 0
    inc     %rax
    jmp     .Lclear
.Lclear_done:

    xor     %rax, %rax                  # i = 0
.Lcount:
    cmp     %rdi, %rax                  # i < n ?
    jge     .Ldone
    mov     (%rsi,%rax,8), %r8          # v = data[i]
    incq    (%rcx,%r8,8)                # hist[v]++
    inc     %rax
    jmp     .Lcount
.Ldone:
    ret
    .size histogram, .-histogram
