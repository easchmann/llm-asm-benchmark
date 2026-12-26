    .text
    .globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Clear hist array
    xorl %eax, %eax              # b = 0
.Lclear_loop:
    cmpq %rdx, %rax              # if b >= nbins, done
    jge .Lclear_done
    movq $0, (%rcx,%rax,8)       # hist[b] = 0
    incq %rax
    jmp .Lclear_loop
.Lclear_done:

    # Counting loop
    xorl %eax, %eax              # i = 0
.Lcount_loop:
    cmpq %rdi, %rax              # if i >= n, done
    jge .Lcount_done
    movq (%rsi,%rax,8), %r8      # load data[i]
    incq (%rcx,%r8,8)            # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
