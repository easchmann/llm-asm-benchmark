.globl prefix_sum
.type prefix_sum,@function

prefix_sum:
    xor     %rax, %rax          /* s = 0 */
    xor     %rcx, %rcx          /* i = 0 */

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
