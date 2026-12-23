.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Clear hist: for b = 0; b < nbins; b++) hist[b] = 0;
    xorq %rax, %rax              # b = 0
.Lclear_loop:
    cmpq %rax, %rdx
    jle .Lclear_done
    movq $0, (%rcx, %rax, 8)     # hist[b] = 0
    incq %rax
    jmp .Lclear_loop
.Lclear_done:

    # Count: for i = 0; i < n; i++) hist[data[i]]++;
    xorq %rax, %rax              # i = 0
.Lcount_loop:
    cmpq %rax, %rdi
    jle .Lcount_done
    movq (%rsi, %rax, 8), %r8    # r8 = data[i]
    incq (%rcx, %r8, 8)          # hist[data[i]]++
    incq %rax
    jmp .Lcount_loop
.Lcount_done:

    ret
