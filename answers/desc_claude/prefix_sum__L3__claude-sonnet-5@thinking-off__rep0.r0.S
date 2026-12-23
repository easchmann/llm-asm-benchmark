.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     %rax, %rax        /* running sum */
    xor     %rcx, %rcx        /* index */

.loop:
    cmp     %rdi, %rcx
    jge     .done
    movq    (%rsi,%rcx,8), %r8
    add     %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .loop

.done:
    ret

.size prefix_sum, .-prefix_sum
