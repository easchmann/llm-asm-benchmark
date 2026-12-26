.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    xor     %rax, %rax          /* running sum accumulator */
    xor     %rcx, %rcx          /* loop index */

.loop:
    cmp     %rdi, %rcx
    jge     .done
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .loop

.done:
    ret
