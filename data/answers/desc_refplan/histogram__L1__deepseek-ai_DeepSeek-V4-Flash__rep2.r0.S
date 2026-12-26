.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Clear hist
    xor %eax, %eax                     # b = 0
.Lclear_loop:
    cmpq %rdx, %rax
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)
    incq %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count occurrences
    xor %eax, %eax                     # i = 0
.Lcount_loop:
    cmpq %rdi, %rax
    jge .Lcount_done
    movq (%rsi,%rax,8), %r8            # data[i]
    incq (%rcx,%r8,8)                  # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
