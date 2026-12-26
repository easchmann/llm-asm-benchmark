.globl heat3d
.type heat3d, @function

/*
 * Function: heat3d
 * Arguments (System V AMD64 ABI):
 *   rdi = tsteps (long)
 *   rsi = n (long)
 *   rdx = A (double*)
 *   rcx = B (double*)
 */

heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Check if n <= 2 (no interior points) */
    cmpq $3, %r13
    jl .done
    
    /* Precompute n*n for indexing */
    movq %r13, %rax
    imulq %r13, %rax       /* rax = n*n */
    movq %rax, %r11        /* r11 = n*n */
    
    xorq %rbx, %rbx        /* rbx = timestep counter */
    
.tstep_loop:
    cmpq %rbx, %r12
    jle .done
    
    /* First phase: compute B from A */
    xorq %r8, %r8          /* r8 = i */
    
.i_loop_a:
    cmpq $1, %r8
    jl .i_next_a
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jge .switch_phase
    
    xorq %r9, %r9          /* r9 = j */
    
.j_loop_a:
    cmpq $1, %r9
    jl .j_next_a
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r9
    jge .i_next_a
    
    xorq %r10, %r10        /* r10 = k */
    
.k_loop_a:
    cmpq $1, %r10
    jl .k_next_a
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r10
    jge .j_next_a
    
    /* Compute index for (i, j, k): (i*n + j)*n + k */
    movq %r8, %rax
    imulq %r13, %rax       /* rax = i*n */
    addq %r9, %rax         /* rax = i*n + j */
    imulq %r13, %rax       /* rax = (i*n + j)*n */
    addq %r10, %rax        /* rax = (i*n + j)*n + k */
    
    /* Load A[i][j][k] */
    movsd 0(%r14, %rax, 8), %xmm0
    
    /* Compute Laplacian term */
    /* (A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])*0.125 */
    
    /* A[i+1][j][k] */
    movq %r11, %rcx
    addq %rax, %rcx
    movsd 0(%r14, %rcx, 8), %xmm1
    
    /* A[i-1][j][k] */
    movq %rax, %rcx
    subq %r11, %rcx
    movsd 0(%r14, %rcx, 8), %xmm2
    
    /* A[i][j+1][k] */
    movq %rax, %rcx
    addq %r13, %rcx
    imulq $8, %rcx
    movsd 0(%r14, %rcx), %xmm3
    
    /* A[i][j-1][k] */
    movq %rax, %rcx
    subq %r13, %rcx
    imulq $8, %rcx
    movsd 0(%r14, %rcx), %xmm4
    
    /* A[i][j][k+1] */
    movq %rax, %rcx
    addq $1, %rcx
    movsd 0(%r14, %rcx, 8), %xmm5
    
    /* A[i][j][k-1] */
    movq %rax, %rcx
    subq $1, %rcx
    movsd 0(%r14, %rcx, 8), %xmm6
    
    /* Compute Laplacian in x */
    addsd %xmm2, %xmm1
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm1
    mulsd .coeff(%rip), %xmm1
    
    /* Laplacian in y */
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm3
    mulsd .coeff(%rip), %xmm3
    
    /* Laplacian in z */
    addsd %xmm6, %xmm5
    movsd 0(%r14, %rax, 8), %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    mulsd .coeff(%rip), %xmm5
    
    /* Sum up: A[i][j][k] + lap_x + lap_y + lap_z */
    movsd 0(%r14, %rax, 8), %xmm0
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    
    /* Store in B[i][j][k] */
    movsd %xmm0, 0(%r15, %rax, 8)
    
.k_next_a:
    addq $1, %r10
    jmp .k_loop_a
    
.j_next_a:
    addq $1, %r9
    jmp .j_loop_a
    
.i_next_a:
    addq $1, %r8
    jmp .i_loop_a
    
.switch_phase:
    /* Second phase: compute A from B */
    xorq %r8, %r8          /* r8 = i */
    
.i_loop_b:
    cmpq $1, %r8
    jl .next_tstep
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jge .next_tstep
    
    xorq %r9, %r9          /* r9 = j */
    
.j_loop_b:
    cmpq $1, %r9
    jl .j_next_b
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r9
    jge .i_next_b
    
    xorq %r10, %r10        /* r10 = k */
    
.k_loop_b:
    cmpq $1, %r10
    jl .k_next_b
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r10
    jge .j_next_b
    
    /* Compute index for (i, j, k) */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    
    /* Load B[i][j][k] and compute Laplacian from B */
    movsd 0(%r15, %rax, 8), %xmm0
    
    /* B[i+1][j][k] */
    movq %r11, %rcx
    addq %rax, %rcx
    movsd 0(%r15, %rcx, 8), %xmm1
    
    /* B[i-1][j][k] */
    movq %rax, %rcx
    subq %r11, %rcx
    movsd 0(%r15, %rcx, 8), %xmm2
    
    /* B[i][j+1][k] */
    movq %rax, %rcx
    addq %r13, %rcx
    imulq $8, %rcx
    movsd 0(%r15, %rcx), %xmm3
    
    /* B[i][j-1][k] */
    movq %rax, %rcx
    subq %r13, %rcx
    imulq $8, %rcx
    movsd 0(%r15, %rcx), %xmm4
    
    /* B[i][j][k+1] */
    movq %rax, %rcx
    addq $1, %rcx
    movsd 0(%r15, %rcx, 8), %xmm5
    
    /* B[i][j][k-1] */
    movq %rax, %rcx
    subq $1, %rcx
    movsd 0(%r15, %rcx, 8), %xmm6
    
    /* Compute Laplacian in x */
    addsd %xmm2, %xmm1
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm1
    mulsd .coeff(%rip), %xmm1
    
    /* Laplacian in y */
    addsd %xmm4, %xmm3
    movsd 0(%r15, %rax, 8), %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm3
    mulsd .coeff(%rip), %xmm3
    
    /* Laplacian in z */
    addsd %xmm6, %xmm5
    movsd 0(%r15, %rax, 8), %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    mulsd .coeff(%rip), %xmm5
    
    /* Sum up */
    movsd 0(%r15, %rax, 8), %xmm0
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm5, %xmm0
    
    /* Store in A[i][j][k] */
    movsd %xmm0, 0(%r14, %rax, 8)
    
.k_next_b:
    addq $1, %r10
    jmp .k_loop_b
    
.j_next_b:
    addq $1, %r9
    jmp .j_loop_b
    
.i_next_b:
    addq $1, %r8
    jmp .i_loop_b
    
.next_tstep:
    addq $1, %rbx
    jmp .tstep_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.section .rodata
.coeff:
    .double 0.125
