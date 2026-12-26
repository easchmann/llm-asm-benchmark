/* jacobi2d implementation in x86-64 assembly
   void jacobi2d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

.text
.globl jacobi2d

jacobi2d:
    /* Argument registers (System V):
       rdi = tsteps (number of time steps)
       rsi = n (matrix size)
       rdx = A (pointer to matrix A)
       rcx = B (pointer to matrix B)
    */
    
    /* Check if tsteps <= 0 */
    test rdi, rdi
    jle .L_end
    
    /* Check if n <= 2 (no interior points) */
    cmp rsi, 2
    jle .L_end
    
    /* Save callee-saved registers we'll use */
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8  /* Align stack to 16 bytes */
    
    /* r12 = tsteps
       r13 = n
       r14 = A
       r15 = B
    */
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    
    /* Load constant 0.2 for scalar fallback */
    movsd xmm7, [.LC0]  /* xmm7 = 0.2 */
    vmovddup xmm6, xmm7  /* xmm6 = [0.2, 0.2] for SSE operations */
    vbroadcastsd ymm5, xmm7  /* ymm5 = [0.2, 0.2, 0.2, 0.2] for AVX */
    
.L_time_loop:
    /* First nested loop: B = 0.2 * (A + neighbors) */
    mov r8, 1  /* i = 1 */
    
.L_outer1:
    cmp r8, r13
    jge .L_outer1_end
    sub r8, 1  /* i-1 for offset calculation */
    
    mov r9, 1  /* j = 1 */
    
.L_inner1:
    cmp r9, r13
    jge .L_inner1_end
    sub r9, 1  /* j-1 for offset calculation */
    
    /* Calculate indices:
       i_n = i * n = (r8+1) * r13
       idx_center = i_n + j = (r8+1)*r13 + (r9+1)
       idx_left = i_n + j - 1 = (r8+1)*r13 + r9
       idx_right = i_n + j + 1 = (r8+1)*r13 + (r9+2)
       idx_up = (i-1)*n + j = r8*r13 + (r9+1)
       idx_down = (i+1)*n + j = (r8+2)*r13 + (r9+1)
    */
    
    /* Calculate (i+1)*n */
    mov rax, r8
    add rax, 1
    imul rax, r13
    
    /* Load A[i*n + j] (center) */
    movsd xmm0, [r14 + rax*8 + r9*8 + 8]
    
    /* Load A[i*n + j-1] (left) */
    movsd xmm1, [r14 + rax*8 + r9*8]
    
    /* Load A[i*n + j+1] (right) */
    movsd xmm2, [r14 + rax*8 + r9*8 + 16]
    
    /* Load A[(i-1)*n + j] (up) */
    mov rbx, r8
    imul rbx, r13
    movsd xmm3, [r14 + rbx*8 + r9*8 + 8]
    
    /* Load A[(i+1)*n + j] (down) */
    mov rbx, r8
    add rbx, 2
    imul rbx, r13
    movsd xmm4, [r14 + rbx*8 + r9*8 + 8]
    
    /* Sum: center + left + right + up + down */
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    addsd xmm0, xmm3
    addsd xmm0, xmm4
    
    /* Multiply by 0.2 */
    mulsd xmm0, xmm7
    
    /* Store to B[i*n + j] */
    mov rax, r8
    add rax, 1
    imul rax, r13
    movsd [r15 + rax*8 + r9*8 + 8], xmm0
    
    add r9, 1
    jmp .L_inner1
    
.L_inner1_end:
    add r8, 1
    jmp .L_outer1
    
.L_outer1_end:
    
    /* Second nested loop: A = 0.2 * (B + neighbors) */
    mov r8, 1  /* i = 1 */
    
.L_outer2:
    cmp r8, r13
    jge .L_outer2_end
    sub r8, 1  /* i-1 for offset calculation */
    
    mov r9, 1  /* j = 1 */
    
.L_inner2:
    cmp r9, r13
    jge .L_inner2_end
    sub r9, 1  /* j-1 for offset calculation */
    
    /* Calculate (i+1)*n */
    mov rax, r8
    add rax, 1
    imul rax, r13
    
    /* Load B[i*n + j] (center) */
    movsd xmm0, [r15 + rax*8 + r9*8 + 8]
    
    /* Load B[i*n + j-1] (left) */
    movsd xmm1, [r15 + rax*8 + r9*8]
    
    /* Load B[i*n + j+1] (right) */
    movsd xmm2, [r15 + rax*8 + r9*8 + 16]
    
    /* Load B[(i-1)*n + j] (up) */
    mov rbx, r8
    imul rbx, r13
    movsd xmm3, [r15 + rbx*8 + r9*8 + 8]
    
    /* Load B[(i+1)*n + j] (down) */
    mov rbx, r8
    add rbx, 2
    imul rbx, r13
    movsd xmm4, [r15 + rbx*8 + r9*8 + 8]
    
    /* Sum: center + left + right + up + down */
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    addsd xmm0, xmm3
    addsd xmm0, xmm4
    
    /* Multiply by 0.2 */
    mulsd xmm0, xmm7
    
    /* Store to A[i*n + j] */
    mov rax, r8
    add rax, 1
    imul rax, r13
    movsd [r14 + rax*8 + r9*8 + 8], xmm0
    
    add r9, 1
    jmp .L_inner2
    
.L_inner2_end:
    add r8, 1
    jmp .L_outer2
    
.L_outer2_end:
    
    /* Decrement tsteps and continue if not zero */
    dec r12
    jnz .L_time_loop
    
    /* Restore registers */
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
.L_end:
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2
