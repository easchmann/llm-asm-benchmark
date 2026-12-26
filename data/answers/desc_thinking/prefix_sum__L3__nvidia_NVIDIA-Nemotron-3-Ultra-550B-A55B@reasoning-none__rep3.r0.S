.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
     * rdi = n (long)
     * rsi = a (const long*)
     * rdx = out (long*)
     */

    /* If n == 1, handle directly to avoid loop overhead */
    cmpq $1, %rdi
    je .L_n_eq_1

    /* Use 128-bit vector registers (SSE2) for 2 elements per iteration */
    movq %rdi, %rcx         /* rcx = n */
    shrq $1, %rcx           /* rcx = n / 2 (number of vector iterations) */
    testq %rcx, %rcx
    jz .L_scalar_only       /* If n < 2, fall through to scalar */

    /* Initialize running sum to 0 */
    pxor %xmm0, %xmm0       /* xmm0 = [0, 0] (running sum for two lanes) */

    /* r8 = a, r9 = out */
    movq %rsi, %r8
    movq %rdx, %r9

.L_vec_loop:
    /* Load 2 elements from a */
    movdqu (%r8), %xmm1
    /* Add running sum */
    paddq %xmm0, %xmm1
    /* Store to out */
    movdqu %xmm1, (%r9)
    /* Broadcast the second element (index 1) of xmm1 to xmm0 for next iteration */
    pshufd $0xFF, %xmm1, %xmm0  /* broadcast 64-bit element 1 to both lanes */
    /* Advance pointers by 16 bytes (2 elements) */
    addq $16, %r8
    addq $16, %r9
    decq %rcx
    jnz .L_vec_loop

    /* Check if there is a remaining element (n odd) */
    testb $1, %dil
    jz .L_done

.L_scalar_tail:
    /* Load the running sum (second lane of xmm0) */
    movq %xmm0, %rax
    /* Load last element */
    addq (%r8), %rax
    /* Store result */
    movq %rax, (%r9)
    jmp .L_done

.L_scalar_only:
    /* n == 1 case falls here too, but we handle n==1 at top.
     * This is for n==2? Actually n<2 means n==1, but we handled n==1.
     * So this is unreachable? Keep for safety.
     */
    movq (%rsi), %rax
    movq %rax, (%rdx)
    jmp .L_done

.L_n_eq_1:
    movq (%rsi), %rax
    movq %rax, (%rdx)

.L_done:
    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
