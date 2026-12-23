/* x86-64 assembly implementation of jacobi2d function */
.global jacobi2d
.text

/*
 * Arguments (System V AMD64 ABI):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = pointer to A (matrix)
 *   rcx = pointer to B (matrix)
 */

jacobi2d:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov r12, rdi        /* r12 = tsteps */
    mov r13, rsi        /* r13 = n */
    mov r14, rdx        /* r14 = A */
    mov r15, rcx        /* r15 = B */
    
    /* Check if n < 3 or tsteps < 1 (edge case) */
    cmp r13, 3
    jl .jacobi2d_done
    cmp r12, 1
    jl .jacobi2d_done
    
    /* movsd xmm0, 0.2 constant */
    mov rax, 0x3fc999999999999a  /* 0.2 in double format */
    mov [rsp - 8], rax
    movsd xmm0, [rsp - 8]
    
    xor r8, r8          /* r8 = t counter */
    
.tstep_loop:
    cmp r8, r12
    jge .jacobi2d_done
    
    /* First loop: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j]) */
    mov r9, 1           /* r9 = i counter */
    
.first_loop_i:
    cmp r9, r13
    jge .first_loop_done
    sub r9, 1           /* check i < n-1 */
    cmp r9, r13
    jge .first_loop_done
    add r9, 1
    
    mov r10, 1          /* r10 = j counter */
    
.first_loop_j:
    cmp r10, r13
    jge .first_loop_j_done
    sub r10, 1          /* check j < n-1 */
    cmp r10, r13
    jge .first_loop_j_done
    add r10, 1
    
    /* Calculate index: i * n + j */
    mov rax, r9
    imul rax, r13
    add rax, r10
    
    /* Load A[i,j] */
    movsd xmm1, [r14 + rax*8]
    
    /* Load A[i,j-1] */
    mov rbx, r10
    sub rbx, 1
    mov rax, r9
    imul rax, r13
    add rax, rbx
    movsd xmm2, [r14 + rax*8]
    addsd xmm1, xmm2
    
    /* Load A[i,j+1] */
    mov rbx, r10
    add rbx, 1
    mov rax, r9
    imul rax, r13
    add rax, rbx
    movsd xmm2, [r14 + rax*8]
    addsd xmm1, xmm2
    
    /* Load A[i+1,j] */
    mov rax, r9
    add rax, 1
    imul rax, r13
    add rax, r10
    movsd xmm2, [r14 + rax*8]
    addsd xmm1, xmm2
    
    /* Load A[i-1,j] */
    mov rax, r9
    sub rax, 1
    imul rax, r13
    add rax, r10
    movsd xmm2, [r14 + rax*8]
    addsd xmm1, xmm2
    
    /* Multiply by 0.2 */
    mulsd xmm1, xmm0
    
    /* Store in B[i,j] */
    mov rax, r9
    imul rax, r13
    add rax, r10
    movsd [r15 + rax*8], xmm1
    
    inc r10
    jmp .first_loop_j
    
.first_loop_j_done:
    inc r9
    jmp .first_loop_i
    
.first_loop_done:
    /* Second loop: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j]) */
    mov r9, 1           /* r9 = i counter */
    
.second_loop_i:
    cmp r9, r13
    jge .second_loop_done
    sub r9, 1
    cmp r9, r13
    jge .second_loop_done
    add r9, 1
    
    mov r10, 1          /* r10 = j counter */
    
.second_loop_j:
    cmp r10, r13
    jge .second_loop_j_done
    sub r10, 1
    cmp r10, r13
    jge .second_loop_j_done
    add r10, 1
    
    /* Calculate index: i * n + j */
    mov rax, r9
    imul rax, r13
    add rax, r10
    
    /* Load B[i,j] */
    movsd xmm1, [r15 + rax*8]
    
    /* Load B[i,j-1] */
    mov rbx, r10
    sub rbx, 1
    mov rax, r9
    imul rax, r13
    add rax, rbx
    movsd xmm2, [r15 + rax*8]
    addsd xmm1, xmm2
    
    /* Load B[i,j+1] */
    mov rbx, r10
    add rbx, 1
    mov rax, r9
    imul rax, r13
    add rax, rbx
    movsd xmm2, [r15 + rax*8]
    addsd xmm1, xmm2
    
    /* Load B[i+1,j] */
    mov rax, r9
    add rax, 1
    imul rax, r13
    add rax, r10
    movsd xmm2, [r15 + rax*8]
    addsd xmm1, xmm2
    
    /* Load B[i-1,j] */
    mov rax, r9
    sub rax, 1
    imul rax, r13
    add rax, r10
    movsd xmm2, [r15 + rax*8]
    addsd xmm1, xmm2
    
    /* Multiply by 0.2 */
    mulsd xmm1, xmm0
    
    /* Store in A[i,j] */
    mov rax, r9
    imul rax, r13
    add rax, r10
    movsd [r14 + rax*8], xmm1
    
    inc r10
    jmp .second_loop_j
    
.second_loop_j_done:
    inc r9
    jmp .second_loop_i
    
.second_loop_done:
    inc r8
    jmp .tstep_loop
    
.jacobi2d_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
