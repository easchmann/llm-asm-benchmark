.globl histogram
.text
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor     %rax, %rax
histogram_zero_loop:
    cmp     %rdx, %rax
    jge     histogram_zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     histogram_zero_loop
histogram_zero_done:
    xor     %rax, %rax
histogram_main_loop:
    cmp     %rdi, %rax
    jge     histogram_done
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    inc     %rax
    jmp     histogram_main_loop
histogram_done:
    ret
