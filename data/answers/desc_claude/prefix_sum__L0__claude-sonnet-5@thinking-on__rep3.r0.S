.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq %rax, %rax        /* s = 0 */
    xorq %rcx, %rcx        /* i = 0 */

.loop:
    cmpq %rdi, %rcx
    jge .done

    addq (%rsi,%rcx,8), %rax
    movq %rax, (%rdx,%rcx,8)

    incq %rcx
    jmp .loop

.done:
    ret
