.globl histogram
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Clear hist: for b = 0; b < nbins; b++) hist[b] = 0;
    xor eax, eax                 # b = 0
.Lclear_loop:
    cmp rax, rdx
    jge .Lclear_done
    movq $0, (%rcx, rax, 8)      # hist[b] = 0
    inc rax
    jmp .Lclear_loop
.Lclear_done:

    # Count: for i = 0; i < n; i++) hist[data[i]]++;
    xor eax, eax                 # i = 0
.Lcount_loop:
    cmp rax, rdi
    jge .Lcount_done
    mov (%rsi, rax, 8), r8       # r8 = data[i]
    incq (%rcx, r8, 8)           # hist[data[i]]++
    inc rax
    jmp .Lcount_loop
.Lcount_done:

    ret
