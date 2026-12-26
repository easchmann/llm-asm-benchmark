.globl prefix_sum
.text
.type prefix_sum,@function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     %rax, %rax        /* running sum */
    xor     %rcx, %rcx        /* index */

.loop:
    cmp     %rdi, %rcx
    jge     .done
    mov     (%rsi, %rcx, 8), %r8
    add     %r8, %rax
    mov     %rax, (%rdx, %rcx, 8)
    inc     %rcx
    jmp     .loop

.done:
    ret
