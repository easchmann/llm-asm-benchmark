.globl histogram
.type histogram,@function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor     %rax, %rax
zero_loop:
    cmp     %rdx, %rax
    jge     zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     zero_loop
zero_done:

    xor     %rax, %rax
main_loop:
    cmp     %rdi, %rax
    jge     main_done
    mov     (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    inc     %rax
    jmp     main_loop
main_done:
    ret

.size histogram, .-histogram
