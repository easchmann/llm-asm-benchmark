/* x86-64 assembly implementation of syrk function
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Calling convention (System V AMD64 ABI):
 * rdi = n
 * rsi = m
 * xmm0 = alpha (double)
 * xmm1 = beta (double)
 * rdx = C pointer
 * rcx = A pointer
 */

.section .text
.globl syrk
.type syrk, @function

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save parameters */
    mov %rdi, %r12              /* n */
    mov %rsi, %r13              /* m */
    movsd %xmm0, %xmm8          /* alpha */
    movsd %xmm1, %xmm9          /* beta */
    mov %rdx, %r14              /* C pointer */
    mov %rcx, %r15              /* A pointer */
    
    /* Check if n <= 0 or m <= 0 */
    cmp $0, %r12
    jle .done
    cmp $0, %r13
    jle .done
    
    xor %r10, %r10              /* i = 0 */
    
.loop_i:
    cmp %r12, %r10
    jge .done
    
    xor %r11, %r11              /* j = 0 */
    
.loop_j:
    cmp %r10, %r11              /* j <= i? */
    jg .next_i
    
    /* Calculate C[i][j] index: i*n + j */
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r14, %rax, 8), %rbx   /* rbx = &C[i*n + j] */
    
    /* Load beta*C[i][j] */
    movsd (%rbx), %xmm2
    mulsd %xmm9, %xmm2
    
    /* Initialize accumulator for A[i][*] dot A[j][*] */
    xorpd %xmm3, %xmm3
    
    xor %r8, %r8                /* k = 0 */
    
.loop_k:
    cmp %r13, %r8
    jge .accumulate_done
    
    /* Load A[i][k] */
    mov %r10, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd (%r15, %rax, 8), %xmm4
    
    /* Load A[j][k] */
    mov %r11, %rax
    imul %r13, %rax
    add %r8, %rax
    movsd (%r15, %rax, 8), %xmm5
    
    /* Multiply A[i][k] * A[j][k] */
    mulsd %xmm5, %xmm4
    
    /* Add to accumulator */
    addsd %xmm4, %xmm3
    
    inc %r8
    jmp .loop_k
    
.accumulate_done:
    /* Multiply accumulator by alpha */
    mulsd %xmm8, %xmm3
    
    /* Add beta*C[i][j] */
    addsd %xmm2, %xmm3
    
    /* Store result back to C[i][j] */
    movsd %xmm3, (%rbx)
    
    inc %r11
    jmp .loop_j
    
.next_i:
    inc %r10
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size syrk, .-syrk
