.globl popcount

.text
popcount:
    /* Arguments: n = rdi, a = rsi, counts = rdx */
    test    %rdi, %rdi
    jle     .done

.loop:
    movq    (%rsi), %rax
    add     $8, %rsi
    popcnt  %rax, %rcx
    movq    %rcx, (%rdx)
    add     $8, %rdx
    dec     %rdi
    jnz     .loop

.done:
    ret
