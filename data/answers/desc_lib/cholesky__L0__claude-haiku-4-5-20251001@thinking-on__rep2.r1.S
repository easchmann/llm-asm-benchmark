.globl cholesky

cholesky:
    /* rdi = n, rsi = A (pointer to matrix) */
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    test rdi, rdi
    jle .return_zero
    
    mov r12, rdi        /* r12 = n */
    xor r13, r13        /* j = 0 */
    
.j_loop:
    cmp r13, r12
    jge .return_zero
    
    /* d = A[j*n + j] */
    mov rax, r13
    imul rax, r12
    add rax, r13
    movsd xmm0, [rsi + rax*8]
    
    /* for k = 0 to j-1: d -= A[j*n + k] * A[j*n + k] */
    xor r15, r15
    
.k_loop_1:
    cmp r15, r13
    jge .k_loop_1_end
    
    mov rax, r13
    imul rax, r12
    add rax, r15
    movsd xmm1, [rsi + rax*8]
    mulsd xmm1, xmm1
    subsd xmm0, xmm1
    
    inc r15
    jmp .k_loop_1
    
.k_loop_1_end:
    /* check if d > 0 */
    xorpd xmm1, xmm1
    comisd xmm0, xmm1
    jbe .not_positive
    
    /* d = sqrt(d) */
    sqrtsd xmm0, xmm0
    
    /* A[j*n + j] = d */
    mov rax, r13
    imul rax, r12
    add rax, r13
    movsd [rsi + rax*8], xmm0
    
    /* for i = j+1 to n-1 */
    mov r14, r13
    inc r14
    
.i_loop:
    cmp r14, r12
    jge .i_loop_end
    
    /* s = A[i*n + j] */
    mov rax, r14
    imul rax, r12
    add rax, r13
    movsd xmm2, [rsi + rax*8]
    
    /* for k = 0 to j-1: s -= A[i*n + k] * A[j*n + k] */
    xor r15, r15
    
.k_loop_2:
    cmp r15, r13
    jge .k_loop_2_end
    
    mov rax, r14
    imul rax, r12
    add rax, r15
    movsd xmm3, [rsi + rax*8]
    
    mov rax, r13
    imul rax, r12
    add rax, r15
    movsd xmm4, [rsi + rax*8]
    
    mulsd xmm3, xmm4
    subsd xmm2, xmm3
    
    inc r15
    jmp .k_loop_2
    
.k_loop_2_end:
    /* A[i*n + j] = s / d */
    divsd xmm2, xmm0
    mov rax, r14
    imul rax, r12
    add rax, r13
    movsd [rsi + rax*8], xmm2
    
    inc r14
    jmp .i_loop
    
.i_loop_end:
    inc r13
    jmp .j_loop
    
.not_positive:
    mov rax, r13
    inc rax
    jmp .done
    
.return_zero:
    xor rax, rax
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
