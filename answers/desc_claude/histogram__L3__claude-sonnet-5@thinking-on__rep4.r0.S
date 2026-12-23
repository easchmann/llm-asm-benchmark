.globl histogram
.text
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor     %r8, %r8
zero_loop:
    cmp     %rdx, %r8
    jge     zero_done
    movq    $0, (%rcx,%r8,8)
    inc     %r8
    jmp     zero_loop
zero_done:

    xor     %r8, %r8
main_loop:
    cmp     %rdi, %r8
    jge     main_done
    mov     (%rsi,%r8,8), %rax
    incq    (%rcx,%rax,8)
    inc     %r8
    jmp     main_loop
main_done:
    ret
