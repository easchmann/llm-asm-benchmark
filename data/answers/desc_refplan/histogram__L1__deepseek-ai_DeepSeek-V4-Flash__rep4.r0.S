.globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
histogram:
    # Clear hist array
    xorl %eax, %eax                # b = 0 loop counter (64-bit)
.Lclear_loop:
    cmpq %rdx, %rax                # if b >= nbins, exit
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)         # hist[b] = 0
    incq %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count occurrences
    xorl %eax, %eax                # i = 0 loop counter (64-bit)
.Lcount_loop:
    cmpq %rdi, %rax                # if i >= n, exit
    jge .Lcount_done
    movq (%rsi,%rax,8), %r8        # r8 = data[i] (load value)
    incq (%rcx,%r8,8)              # hist[data[i]] += 1
    incq %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
