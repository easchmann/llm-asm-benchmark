.globl heat3d
.type heat3d, @function

/*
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
    subq $8, %rsp           /* Align stack to 16 bytes */
    
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Check if n < 3 (no interior points) */
    cmpq $3, %r13
    jl .done
    
    /* Precompute n*n */
    movq %r13, %rax
    imulq %r13, %rax       /* rax = n*n */
    movq %rax, %rbx        /* rbx = n*n */
    
    xorq %r8, %r8          /* r8 = timestep counter */
    
.tstep_loop:
    cmpq %r8, %r12
    jle .done
    
    /* First phase: compute B from A */
    movq $1, %r9           /* r9 = i */
    
.i_loop_a:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r9
    jge .switch_phase
    
    movq $1, %r10          /* r10 = j */
    
.j_loop_a:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r10
    jge .i_next_a
    
    movq $1, %r11          /* r11 = k */
    
.k_loop_a:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r11
    jge .j_next_a
    
    /* Compute index for (i, j, k): (i*n + j)*n + k */
    movq %r9, %rax
    imulq %r13, %rax       /* rax = i*n */
    addq %r10, %rax        /* rax = i*n + j */
    imulq %r13, %rax       /* rax = (i*n + j)*n */
    addq %r11, %rax        /* rax = index, in elements */
    
    /* Load A[i][j][k] */
    movsd (%r14, %rax, 8), %xmm0
    
    /* A[i+1][j][k] index = index + n*n */
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    /* A[i-1][j][k] index = index - n*n */
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r14, %rcx, 8), %xmm2
    
    /* Laplacian in i: (A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]) */
    addsd %xmm2, %xmm1    /* xmm1 = A[i+1] + A[i-1] */
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7    /* xmm7 = 2*A[i][j][k] */
    subsd %xmm7, %xmm1    /* xmm1 = A[i+1] - 2*A[i] + A[i-1] */
    mulsd .coeff(%rip), %xmm1  /* xmm1 *= 0.125 */
    
    /* A[i][j+1][k] index = index + n */
    movq %rax, %rcx
    addq %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm3
    
    /* A[i][j-1][k] index = index - n */
    movq %rax, %rcx
    subq %r13, %rcx
    movsd (%r14, %rcx, 8), %xmm4
    
    /* Laplacian in j: (A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]) */
    addsd %xmm4, %xmm3    /* xmm3 = A[j+1] + A[j-1] */
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7    /* xmm7 = 2*A[i][j][k] */
    subsd %xmm7, %xmm3    /* xmm3 = A[j+1] - 2*A[j] + A[j-1] */
    mulsd .coeff(%rip), %xmm3  /* xmm3 *= 0.125 */
    
    /* A[i][j][k+1] index = index + 1 */
    movq %rax, %rcx
    addq $1, %rcx
    movsd (%r14, %rcx, 8), %xmm5
    
    /* A[i][j][k-1] index = index - 1 */
    movq %rax, %rcx
    subq $1, %rcx
    movsd (%r14, %rcx, 8), %xmm6
    
    /* Laplacian in k: (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]) */
    addsd %xmm6, %xmm5    /* xmm5 = A[k+1] + A[k-1] */
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7    /* xmm7 = 2*A[i][j][k] */
    subsd %xmm7, %xmm5    /* xmm5 = A[k+1] - 2*A[k] + A[k-1] */
    mulsd .coeff(%rip), %xmm5  /* xmm5 *= 0.125 */
    
    /* B[i][j][k] = A[i][j][k] + lap_i + lap_j + lap_k */
    movsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    addsd %xmm5, %xmm2
    
    movsd %xmm2, (%r15, %rax, 8)
    
.k_next_a:
    addq $1, %r11
    jmp .k_loop_a
    
.j_next_a:
    addq $1, %r10
    jmp .j_loop_a
    
.i_next_a:
    addq $1, %r9
    jmp .i_loop_a
    
.switch_phase:
    /* Second phase: compute A from B */
    movq $1, %r9           /* r9 = i */
    
.i_loop_b:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r9
    jge .next_tstep
    
    movq $1, %r10          /* r10 = j */
    
.j_loop_b:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r10
    jge .i_next_b
    
    movq $1, %r11          /* r11 = k */
    
.k_loop_b:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r11
    jge .j_next_b
    
    /* Compute index for (i, j, k) */
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    /* Load B[i][j][k] */
    movsd (%r15, %rax, 8), %xmm0
    
    /* B[i+1][j][k] */
    movq %rax, %rcx
    addq %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm1
    
    /* B[i-1][j][k] */
    movq %rax, %rcx
    subq %rbx, %rcx
    movsd (%r15, %rcx, 8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm1
    mulsd .coeff(%rip), %xmm1
    
    /* B[i][j+1][k] */
    movq %rax, %rcx
    addq %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm3
    
    /* B[i][j-1][k] */
    movq %rax, %rcx
    subq %r13, %rcx
    movsd (%r15, %rcx, 8), %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm3
    mulsd .coeff(%rip), %xmm3
    
    /* B[i][j][k+1] */
    movq %rax, %rcx
    addq $1, %rcx
    movsd (%r15, %rcx, 8), %xmm5
    
    /* B[i][j][k-1] */
    movq %rax, %rcx
    subq $1, %rcx
    movsd (%r15, %rcx, 8), %xmm6
    
    addsd %xmm6, %xmm5
    movsd %xmm0, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm5
    mulsd .coeff(%rip), %xmm5
    
    /* A[i][j][k] = B[i][j][k] + lap_i + lap_j + lap_k */
    movsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    addsd %xmm5, %xmm2
    
    movsd %xmm2, (%r14, %rax, 8)
    
.k_next_b:
    addq $1, %r11
    jmp .k_loop_b
    
.j_next_b:
    addq $1, %r10
    jmp .j_loop_b
    
.i_next_b:
    addq $1, %r9
    jmp .i_loop_b
    
.next_tstep:
    addq $1, %r8
    jmp .tstep_loop
    
.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq

.section .rodata
.coeff:
    .double 0.125
