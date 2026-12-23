.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Prologue - save callee-saved registers */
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

    /* Handle n == 1 case */
    cmpq $1, %rdi
    je .L_n_eq_1

    /* Use SSE2 for vectorized prefix sum (2 elements per iteration) */
    movq %rdi, %rcx         /* rcx = n */
    shrq $1, %rcx           /* rcx = n / 2 (number of vector iterations) */
    testq %rcx, %rcx
    jz .L_scalar_only       /* If n < 2, fall through to scalar */

    /* Initialize running sum to 0 */
    pxor %xmm0, %xmm0       /* xmm0 = [0, 0] */

    /* r8 = a, r9 = out */
    movq %rsi, %r8
    movq %rdx, %r9

.L_vec_loop:
    /* Load 2 elements from a */
    movdqu (%r8), %xmm1
    /* Add running sum from previous iteration */
    paddq %xmm0, %xmm1
    /* Compute inclusive prefix sum within the pair:
     * After paddq: xmm1 = [prev_sum + a[i], prev_sum + a[i+1]]
     * We need: [prev_sum + a[i], prev_sum + a[i] + a[i+1]] */
    movdqa %xmm1, %xmm2
    pslq $63, %xmm2         /* This doesn't work for prefix sum... */
    /* Correct approach: shuffle and add */
    movdqa %xmm1, %xmm2
    pshufd $0x10, %xmm2, %xmm2  /* Broadcast first element (index 0) to second lane */
    paddq %xmm2, %xmm1      /* xmm1[1] += xmm1[0] */
    
    /* Store result */
    movdqu %xmm1, (%r9)
    
    /* Extract second element of xmm1 for next iteration's running sum */
    pshufd $0xFF, %xmm1, %xmm0  /* Broadcast second element (index 1) to both lanes */
    
    /* Advance pointers by 16 bytes (2 elements) */
    addq $16, %r8
    addq $16, %r9
    decq %rcx
    jnz .L_vec_loop

    /* Check if there is a remaining element (n odd) */
    testb $1, %dil
    jz .L_done

.L_scalar_tail:
    /* Load the running sum (from xmm0 low 64 bits) */
    movq %xmm0, %rax
    /* Load last element and add running sum */
    addq (%r8), %rax
    /* Store result */
    movq %rax, (%r9)
    jmp .L_done

.L_scalar_only:
    /* This handles n == 1 case (already handled above) or any fallback */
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
