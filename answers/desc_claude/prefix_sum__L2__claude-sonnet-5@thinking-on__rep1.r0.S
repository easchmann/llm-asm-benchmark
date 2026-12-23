.globl prefix_sum
.text
.type prefix_sum,@function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     rax, rax        /* running sum */
    xor     rcx, rcx        /* index */

.loop:
    cmp     rcx, rdi
    jge     .done
    mov     r8, [rsi + rcx*8]
    add     rax, r8
    mov     [rdx + rcx*8], rax
    inc     rcx
    jmp     .loop

.done:
    ret
