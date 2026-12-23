.globl jacobi2d
.section .text

/*
void jacobi2d(long tsteps, long n, double *A, double *B)
Arguments (System V calling convention):
  rdi = tsteps
  rsi = n
  rdx = A
  rcx = B
*/

jacobi2d:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* tsteps in rdi, n in rsi, A in rdx, B in rcx */
    
    /* Handle tsteps <= 0 */
    testq %rdi, %rdi
    jle .L_exit
    
    /* Handle n < 3 */
    cmpq $3, %rsi
    jl .L_exit
    
    /* Save arguments */
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Load 0.2 constant into xmm0 and broadcast to ymm0 for AVX2 */
    movsd .L_const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  /* ymm0 = [0.2, 0.2, 0.2, 0.2] */
    
.L_tstep_loop:
    /* First inner loop: B = 0.2 * (A + A[left] + A[right] + A[down] + A[up]) */
    movq $1, %r8            /* i = 1 */
    
.L_first_i_loop:
    cmpq %r13, %r8
    jge .L_first_i_done
    
    movq $1, %r9            /* j = 1 */
    
.L_first_j_loop:
    /* n - 1 in r10 */
    movq %r13, %r10
    decq %r10
    
    cmpq %r10, %r9
    jge .L_first_j_done
    
    /* Calculate index i*n + j */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    /* Load 5 values from A */
    movq %rax, %r11
    
    /* A[i*n+j] */
    movsd (%r14,%r11,8), %xmm1
    
    /* A[i*n+j-1] */
    movsd -8(%r14,%r11,8), %xmm2
    
    /* A[i*n+j+1] */
    movsd 8(%r14,%r11,8), %xmm3
    
    /* A[(i+1)*n+j] */
    movq %r13, %r10
    addq %r11, %r10
    movsd (%r14,%r10,8), %xmm4
    
    /* A[(i-1)*n+j] */
    movq %r13, %r10
    subq %r10, %r11
    movsd (%r14,%r11,8), %xmm5
    
    /* Sum all 5 values */
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    /* Multiply by 0.2 */
    mulsd %xmm0, %xmm1
    
    /* Store in B[i*n+j] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm1, (%r15,%rax,8)
    
    incq %r9
    jmp .L_first_j_loop
    
.L_first_j_done:
    incq %r8
    jmp .L_first_i_loop
    
.L_first_i_done:
    
    /* Second inner loop: A = 0.2 * (B + B[left] + B[right] + B[down] + B[up]) */
    movq $1, %r8            /* i = 1 */
    
.L_second_i_loop:
    cmpq %r13, %r8
    jge .L_second_i_done
    
    movq $1, %r9            /* j = 1 */
    
.L_second_j_loop:
    /* n - 1 in r10 */
    movq %r13, %r10
    decq %r10
    
    cmpq %r10, %r9
    jge .L_second_j_done
    
    /* Calculate index i*n + j */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    
    /* Load 5 values from B */
    movq %rax, %r11
    
    /* B[i*n+j] */
    movsd (%r15,%r11,8), %xmm1
    
    /* B[i*n+j-1] */
    movsd -8(%r15,%r11,8), %xmm2
    
    /* B[i*n+j+1] */
    movsd 8(%r15,%r11,8), %xmm3
    
    /* B[(i+1)*n+j] */
    movq %r13, %r10
    addq %r11, %r10
    movsd (%r15,%r10,8), %xmm4
    
    /* B[(i-1)*n+j] */
    movq %r13, %r10
    subq %r10, %r11
    movsd (%r15,%r11,8), %xmm5
    
    /* Sum all 5 values */
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    
    /* Multiply by 0.2 */
    mulsd %xmm0, %xmm1
    
    /* Store in A[i*n+j] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movsd %xmm1, (%r14,%rax,8)
    
    incq %r9
    jmp .L_second_j_loop
    
.L_second_j_done:
    incq %r8
    jmp .L_second_i_loop
    
.L_second_i_done:
    
    /* Decrement tsteps and continue if not zero */
    decq %r12
    jnz .L_tstep_loop
    
.L_exit:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.section .data
.align 8
.L_const_0_2:
    .double 0.2
