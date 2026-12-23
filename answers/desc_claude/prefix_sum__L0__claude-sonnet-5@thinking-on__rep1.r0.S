.globl prefix_sum
.text
prefix_sum:
    xorq    %rax, %rax          /* running sum s = 0 */
    xorq    %rcx, %rcx          /* index i = 0 */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %r8   /* r8 = a[i] */
    addq    %r8, %rax            /* s += a[i] */
    movq    %rax, (%rdx,%rcx,8)  /* out[i] = s */
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
