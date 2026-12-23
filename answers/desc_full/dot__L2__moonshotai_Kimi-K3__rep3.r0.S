    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0          /* sum = 0.0 */
    xorl    %eax, %eax            /* i = 0 */

.Ldot_loop:
    cmpq    %rdi, %rax
    jae     .Ldot_done

    movsd   (%rsi,%rax,8), %xmm1  /* x[i] */
    mulsd   (%rdx,%rax,8), %xmm1  /* x[i] * y[i] */
    addsd   %xmm1, %xmm0          /* sum += ... */

    incq    %rax
    jmp     .Ldot_loop

.Ldot_done:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
