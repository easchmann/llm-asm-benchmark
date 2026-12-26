.globl prefix_sum
.text
.type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     %rax, %rax          /* s = 0 */
    xor     %rcx, %rcx          /* i = 0 */

1:
    cmp     %rdi, %rcx
    jge     3f

    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)

    inc     %rcx
    jmp     1b

3:
    ret

.size prefix_sum, .-prefix_sum
