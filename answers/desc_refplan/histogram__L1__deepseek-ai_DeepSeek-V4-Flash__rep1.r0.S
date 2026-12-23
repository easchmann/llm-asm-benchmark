.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Clear the histogram
    xor %eax, %eax                # b = 0
.Lclear_loop:
    cmp %rdx, %rax                # while b < nbins
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)        # hist[b] = 0
    inc %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count occurrences
    xor %eax, %eax                # i = 0
.Lcount_loop:
    cmp %rdi, %rax                # while i < n
    jge .Lcount_done
    movq (%rsi,%rax,8), %r8       # r8 = data[i]
    incq (%rcx,%r8,8)             # hist[data[i]]++
    inc %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
