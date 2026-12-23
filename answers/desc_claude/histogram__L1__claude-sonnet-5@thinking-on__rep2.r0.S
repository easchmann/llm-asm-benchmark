.text
.globl histogram
.type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor     %r8, %r8
    xor     %rax, %rax

.zero_loop:
    cmp     %rdx, %r8
    jge     .zero_done
    movq    %rax, (%rcx,%r8,8)
    inc     %r8
    jmp     .zero_loop

.zero_done:
    xor     %r8, %r8

.count_loop:
    cmp     %rdi, %r8
    jge     .count_done
    movq    (%rsi,%r8,8), %r9
    incq    (%rcx,%r9,8)
    inc     %r8
    jmp     .count_loop

.count_done:
    ret

.size histogram, .-histogram
