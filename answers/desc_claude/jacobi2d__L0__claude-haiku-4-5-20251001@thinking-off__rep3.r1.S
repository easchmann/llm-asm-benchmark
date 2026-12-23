/* x86-64 assembly implementation of jacobi2d function */
.globl jacobi2d
.text

/*
 * Arguments (System V AMD64 ABI):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = pointer to A (matrix)
 *   rcx = pointer to B (matrix)
 */

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Check if n < 3 or tsteps < 1 (edge case) */
    cmpq $3, %r13
    jl .jacobi2d_done
    cmpq $1, %r12
    jl .jacobi2d_done
    
    /* Load 0.2 constant into xmm0 */
    movabsq $0x3fc999999999999a, %rax
    movq %rax, -8(%rsp)
    movsd -8(%rsp), %xmm0
    
    xorq %r8, %r8          /* r8 = t counter */
    
.tstep_loop:
    cmpq %r12, %r8
    jge .jacobi2d_done
    
    /* First loop: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j]) */
    movq $1, %r9           /* r9 = i counter */
    
.first_loop_i:
    cmpq %r13, %r9
    jge .first_loop_done
    leaq -1(%r9), %rax
    cmpq %r13, %rax
    jge .first_loop_done
    
    movq $1, %r10          /* r10 = j counter */
    
.first_loop_j:
    cmpq %r13, %r10
    jge .first_loop_j_done
    leaq -1(%r10), %rax
    cmpq %r13, %rax
    jge .first_loop_j_done
    
    /* Calculate index: i * n + j */
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    
    /* Load A[i,j] */
    movsd (%r14, %rax, 8), %xmm1
    
    /* Load A[i,j-1] */
    movq %r10, %rbx
    subq $1, %rbx
    movq %r9, %rax
    imulq %r13, %rax
    addq %rbx, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load A[i,j+1] */
    movq %r10, %rbx
    addq $1, %rbx
    movq %r9, %rax
    imulq %r13, %rax
    addq %rbx, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load A[i+1,j] */
    movq %r9, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load A[i-1,j] */
    movq %r9, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r14, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Multiply by 0.2 */
    mulsd %xmm0, %xmm1
    
    /* Store in B[i,j] */
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    incq %r10
    jmp .first_loop_j
    
.first_loop_j_done:
    incq %r9
    jmp .first_loop_i
    
.first_loop_done:
    /* Second loop: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j]) */
    movq $1, %r9           /* r9 = i counter */
    
.second_loop_i:
    cmpq %r13, %r9
    jge .second_loop_done
    leaq -1(%r9), %rax
    cmpq %r13, %rax
    jge .second_loop_done
    
    movq $1, %r10          /* r10 = j counter */
    
.second_loop_j:
    cmpq %r13, %r10
    jge .second_loop_j_done
    leaq -1(%r10), %rax
    cmpq %r13, %rax
    jge .second_loop_j_done
    
    /* Calculate index: i * n + j */
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    
    /* Load B[i,j] */
    movsd (%r15, %rax, 8), %xmm1
    
    /* Load B[i,j-1] */
    movq %r10, %rbx
    subq $1, %rbx
    movq %r9, %rax
    imulq %r13, %rax
    addq %rbx, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load B[i,j+1] */
    movq %r10, %rbx
    addq $1, %rbx
    movq %r9, %rax
    imulq %r13, %rax
    addq %rbx, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load B[i+1,j] */
    movq %r9, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Load B[i-1,j] */
    movq %r9, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15, %rax, 8), %xmm2
    addsd %xmm2, %xmm1
    
    /* Multiply by 0.2 */
    mulsd %xmm0, %xmm1
    
    /* Store in A[i,j] */
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd %xmm1, (%r14, %rax, 8)
    
    incq %r10
    jmp .second_loop_j
    
.second_loop_j_done:
    incq %r9
    jmp .second_loop_i
    
.second_loop_done:
    incq %r8
    jmp .tstep_loop
    
.jacobi2d_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
