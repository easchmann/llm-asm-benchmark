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
    testq rdi, rdi
    jle .L_end
    
    /* Check if n <= 2 (no interior points) */
    cmpq $2, rsi
    jle .L_end
    
    /* Save callee-saved registers we'll use */
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    subq $8, rsp  /* Align stack to 16 bytes */
    
    /* r12 = tsteps
       r13 = n
       r14 = A
       r15 = B
    */
    movq rdi, r12
    movq rsi, r13
    movq rdx, r14
    movq rcx, r15
    
    /* Load constant 0.2 */
    movsd .LC0(%rip), xmm7  /* xmm7 = 0.2 */
    
.L_time_loop:
    /* First nested loop: B = 0.2 * (A + neighbors) */
    movq $1, r8  /* i = 1 */
    
.L_outer1:
    cmpq r8, r13
    jle .L_outer1_end
    
    movq $1, r9  /* j = 1 */
    
.L_inner1:
    cmpq r9, r13
    jle .L_inner1_end
    
    /* Calculate i*n in rax */
    movq r8, rax
    imulq r13, rax
    
    /* Calculate base offset: (i*n + j) * 8 in rax */
    movq rax, r10
    shlq $3, r10
    addq r9, rax
    movq rax, r11
    shlq $3, r11
    
    /* Load A[i*n + j] (center) */
    movsd (r14, r11), xmm0
    
    /* Load A[i*n + j-1] (left) */
    movq r9, rbx
    subq $1, rbx
    movq r10, rax
    addq rbx, rax
    shlq $3, rax
    movsd (r14, rax), xmm1
    
    /* Load A[i*n + j+1] (right) */
    movq r9, rbx
    addq $1, rbx
    movq r10, rax
    addq rbx, rax
    shlq $3, rax
    movsd (r14, rax), xmm2
    
    /* Load A[(i-1)*n + j] (up) */
    movq r8, rbx
    subq $1, rbx
    imulq r13, rbx
    addq r9, rbx
    movq rbx, rax
    shlq $3, rax
    movsd (r14, rax), xmm3
    
    /* Load A[(i+1)*n + j] (down) */
    movq r8, rbx
    addq $1, rbx
    imulq r13, rbx
    addq r9, rbx
    movq rbx, rax
    shlq $3, rax
    movsd (r14, rax), xmm4
    
    /* Sum: center + left + right + up + down */
    addsd xmm1, xmm0
    addsd xmm2, xmm0
    addsd xmm3, xmm0
    addsd xmm4, xmm0
    
    /* Multiply by 0.2 */
    mulsd xmm7, xmm0
    
    /* Store to B[i*n + j] */
    movq r8, rax
    imulq r13, rax
    addq r9, rax
    shlq $3, rax
    movsd xmm0, (r15, rax)
    
    addq $1, r9
    jmp .L_inner1
    
.L_inner1_end:
    addq $1, r8
    jmp .L_outer1
    
.L_outer1_end:
    
    /* Second nested loop: A = 0.2 * (B + neighbors) */
    movq $1, r8  /* i = 1 */
    
.L_outer2:
    cmpq r8, r13
    jle .L_outer2_end
    
    movq $1, r9  /* j = 1 */
    
.L_inner2:
    cmpq r9, r13
    jle .L_inner2_end
    
    /* Calculate i*n in rax */
    movq r8, rax
    imulq r13, rax
    
    /* Calculate base offset: (i*n + j) * 8 */
    movq rax, r10
    addq r9, rax
    movq rax, r11
    shlq $3, r11
    
    /* Load B[i*n + j] (center) */
    movsd (r15, r11), xmm0
    
    /* Load B[i*n + j-1] (left) */
    movq r9, rbx
    subq $1, rbx
    movq r10, rax
    addq rbx, rax
    shlq $3, rax
    movsd (r15, rax), xmm1
    
    /* Load B[i*n + j+1] (right) */
    movq r9, rbx
    addq $1, rbx
    movq r10, rax
    addq rbx, rax
    shlq $3, rax
    movsd (r15, rax), xmm2
    
    /* Load B[(i-1)*n + j] (up) */
    movq r8, rbx
    subq $1, rbx
    imulq r13, rbx
    addq r9, rbx
    movq rbx, rax
    shlq $3, rax
    movsd (r15, rax), xmm3
    
    /* Load B[(i+1)*n + j] (down) */
    movq r8, rbx
    addq $1, rbx
    imulq r13, rbx
    addq r9, rbx
    movq rbx, rax
    shlq $3, rax
    movsd (r15, rax), xmm4
    
    /* Sum: center + left + right + up + down */
    addsd xmm1, xmm0
    addsd xmm2, xmm0
    addsd xmm3, xmm0
    addsd xmm4, xmm0
    
    /* Multiply by 0.2 */
    mulsd xmm7, xmm0
    
    /* Store to A[i*n + j] */
    movq r8, rax
    imulq r13, rax
    addq r9, rax
    shlq $3, rax
    movsd xmm0, (r14, rax)
    
    addq $1, r9
    jmp .L_inner2
    
.L_inner2_end:
    addq $1, r8
    jmp .L_outer2
    
.L_outer2_end:
    
    /* Decrement tsteps and continue if not zero */
    decq r12
    jnz .L_time_loop
    
    /* Restore registers */
    addq $8, rsp
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    
.L_end:
    retq

.section .rodata
.align 8
.LC0:
    .double 0.2
