.section .text
.globl heat3d

/* heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = tsteps */
    mov %rsi, %r13           /* r13 = n */
    mov %rdx, %r14           /* r14 = A */
    mov %rcx, %r15           /* r15 = B */
    
    /* Check if n < 3 or tsteps < 1 */
    cmp $3, %r13
    jl .heat3d_end
    cmp $1, %r12
    jl .heat3d_end
    
    xor %rbx, %rbx           /* rbx = t (timestep counter) */
    
.heat3d_tstep_loop:
    cmp %rbx, %r12
    jle .heat3d_end
    
    /* First inner loop: compute B from A */
    mov $1, %r8              /* i = 1 */
.heat3d_i_loop1:
    cmp %r8, %r13
    jle .heat3d_switch       /* if i >= n, switch arrays */
    sub $2, %r8              /* Check: i < n-1 */
    cmp %r8, %r13
    jg .heat3d_switch
    add $2, %r8              /* Restore i */
    
    mov $1, %r9              /* j = 1 */
.heat3d_j_loop1:
    cmp %r9, %r13
    jle .heat3d_i_inc1
    sub $2, %r9
    cmp %r9, %r13
    jg .heat3d_i_inc1
    add $2, %r9
    
    mov $1, %r10             /* k = 1 */
.heat3d_k_loop1:
    cmp %r10, %r13
    jle .heat3d_j_inc1
    sub $2, %r10
    cmp %r10, %r13
    jg .heat3d_j_inc1
    add $2, %r10
    
    /* Compute index for A[i,j,k] */
    mov %r8, %rax
    imul %r13, %rax          /* rax = i * n */
    add %r9, %rax            /* rax = i*n + j */
    imul %r13, %rax          /* rax = (i*n + j) * n */
    add %r10, %rax           /* rax = (i*n + j)*n + k */
    
    /* Load A[i,j,k] */
    movsd (%r14, %rax, 8), %xmm0
    
    /* Compute stencil sum for i direction */
    mov %r8, %rax
    add $1, %rax             /* i+1 */
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm1  /* A[i+1,j,k] */
    
    mov %r8, %rax
    sub $1, %rax             /* i-1 */
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm2  /* A[i-1,j,k] */
    
    addsd %xmm2, %xmm1       /* xmm1 = A[i+1,j,k] + A[i-1,j,k] */
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1       /* xmm1 = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k] */
    
    /* Compute stencil sum for j direction */
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    add $1, %rcx             /* j+1 */
    add %rcx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm4  /* A[i,j+1,k] */
    
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    sub $1, %rcx             /* j-1 */
    add %rcx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm5  /* A[i,j-1,k] */
    
    addsd %xmm5, %xmm4       /* xmm4 = A[i,j+1,k] + A[i,j-1,k] */
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm4       /* xmm4 = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k] */
    
    /* Compute stencil sum for k direction */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    add $1, %rcx             /* k+1 */
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm6  /* A[i,j,k+1] */
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    sub $1, %rcx             /* k-1 */
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm7  /* A[i,j,k-1] */
    
    addsd %xmm7, %xmm6       /* xmm6 = A[i,j,k+1] + A[i,j,k-1] */
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm6       /* xmm6 = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1] */
    
    /* Combine stencils: multiply by 0.125 and add A[i,j,k] */
    movsd .LC0(%rip), %xmm3  /* xmm3 = 0.125 */
    mulsd %xmm3, %xmm1
    mulsd %xmm3, %xmm4
    mulsd %xmm3, %xmm6
    addsd %xmm4, %xmm1
    addsd %xmm6, %xmm1
    addsd %xmm0, %xmm1       /* xmm1 = final result */
    
    /* Store to B[i,j,k] */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r10
    jmp .heat3d_k_loop1
    
.heat3d_j_inc1:
    inc %r9
    jmp .heat3d_j_loop1
    
.heat3d_i_inc1:
    inc %r8
    jmp .heat3d_i_loop1
    
.heat3d_switch:
    /* Second inner loop: compute A from B (swap roles) */
    mov $1, %r8              /* i = 1 */
.heat3d_i_loop2:
    cmp %r8, %r13
    jle .heat3d_tstep_inc
    sub $2, %r8
    cmp %r8, %r13
    jg .heat3d_tstep_inc
    add $2, %r8
    
    mov $1, %r9              /* j = 1 */
.heat3d_j_loop2:
    cmp %r9, %r13
    jle .heat3d_i_inc2
    sub $2, %r9
    cmp %r9, %r13
    jg .heat3d_i_inc2
    add $2, %r9
    
    mov $1, %r10             /* k = 1 */
.heat3d_k_loop2:
    cmp %r10, %r13
    jle .heat3d_j_inc2
    sub $2, %r10
    cmp %r10, %r13
    jg .heat3d_j_inc2
    add $2, %r10
    
    /* Compute index for B[i,j,k] */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    /* Load B[i,j,k] */
    movsd (%r15, %rax, 8), %xmm0
    
    /* Compute stencil sum for i direction */
    mov %r8, %rax
    add $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm1  /* B[i+1,j,k] */
    
    mov %r8, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm2  /* B[i-1,j,k] */
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1
    
    /* Compute stencil sum for j direction */
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    add $1, %rcx
    add %rcx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm4  /* B[i,j+1,k] */
    
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    sub $1, %rcx
    add %rcx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm5  /* B[i,j-1,k] */
    
    addsd %xmm5, %xmm4
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm4
    
    /* Compute stencil sum for k direction */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    add $1, %rcx
    add %rcx, %rax
    movsd (%r15, %rax, 8), %xmm6  /* B[i,j,k+1] */
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    mov %r10, %rcx
    sub $1, %rcx
    add %rcx, %rax
    movsd (%r15, %rax, 8), %xmm7  /* B[i,j,k-1] */
    
    addsd %xmm7, %xmm6
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm6
    
    /* Combine stencils */
    movsd .LC0(%rip), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm3, %xmm4
    mulsd %xmm3, %xmm6
    addsd %xmm4, %xmm1
    addsd %xmm6, %xmm1
    addsd %xmm0, %xmm1
    
    /* Store to A[i,j,k] */
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %r10
    jmp .heat3d_k_loop2
    
.heat3d_j_inc2:
    inc %r9
    jmp .heat3d_j_loop2
    
.heat3d_i_inc2:
    inc %r8
    jmp .heat3d_i_loop2
    
.heat3d_tstep_inc:
    inc %rbx
    jmp .heat3d_tstep_loop
    
.heat3d_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC0:
    .double 0.125
