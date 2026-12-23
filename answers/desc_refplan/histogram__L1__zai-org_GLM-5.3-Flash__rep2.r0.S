# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx
# Only caller-saved registers are used (rax, r8, rcx, rsi, rdi, rdx).

        .text
        .globl histogram
        .type  histogram, @function
histogram:
        # rax: loop index
        xor     %eax, %eax

.Lclear_loop:
        # Clear hist[0 .. nbins-1] to zero.
        cmp     %rdx, %rax          # compare index with nbins
        jae     .Lclear_done        # while b < nbins
        movq    $0, (%rcx,%rax,8)   # hist[b] = 0
        inc     %rax
        jmp     .Lclear_loop

.Lclear_done:
        xor     %eax, %eax          # i = 0

.Lcount_loop:
        # Count occurrences: hist[data[i]]++
        cmp     %rdi, %rax          # compare i with n
        jae     .Ldone              # while i < n
        mov     (%rsi,%rax,8), %r8  # r8 = data[i]
        incq    (%rcx,%r8,8)        # hist[data[i]] += 1
        inc     %rax
        jmp     .Lcount_loop

.Ldone:
        ret
        .size histogram, .-histogram
