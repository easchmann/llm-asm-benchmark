.globl heat3d
.text

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 */

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Precompute n*n for stride calculations */
    movq %rsi, %r8          /* r8 = n */
    movq %r8, %r9
    imulq %r9, %r9          /* r9 = n*n */
    
    /* Check if tsteps <= 0 */
    testq %rdi, %rdi
    jle .Lend
    
    movq %rdi, %r10         /* r10 = tsteps counter */
    
.Ltstep_loop:
    /* First half: compute B from A */
    movq $1, %r11           /* i = 1 */
    
.Li_loop_1:
    cmpq %r8, %r11
    jge .Li_loop_1_end
    
    movq $1, %r12           /* j = 1 */
    
.Lj_loop_1:
    cmpq %r8, %r12
    jge .Lj_loop_1_end
    
    movq $1, %r13           /* k = 1 */
    
.Lk_loop_1:
    cmpq %r8, %r13
    jge .Lk_loop_1_end
    
    /* Compute index for A[i,j,k]: (i*n + j)*n + k */
    movq %r11, %rax
    imulq %r8, %rax         /* rax = i*n */
    addq %r12, %rax         /* rax = i*n + j */
    imulq %r8, %rax         /* rax = (i*n + j)*n */
    addq %r13, %rax         /* rax = (i*n + j)*n + k */
    
    /* Load center value A[i,j,k] */
    movsd (%rdx,%rax,8), %xmm0
    
    /* Compute i+1 index */
    movq %r11, %rbx
    addq $1, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load A[i+1,j,k] */
    movsd (%rdx,%rbx,8), %xmm1
    
    /* Compute i-1 index */
    movq %r11, %rbx
    subq $1, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load A[i-1,j,k] */
    movsd (%rdx,%rbx,8), %xmm2
    
    /* Compute j+1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    addq $1, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load A[i,j+1,k] */
    movsd (%rdx,%rbx,8), %xmm3
    
    /* Compute j-1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    subq $1, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load A[i,j-1,k] */
    movsd (%rdx,%rbx,8), %xmm4
    
    /* Compute k+1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    addq $1, %rbx
    
    /* Load A[i,j,k+1] */
    movsd (%rdx,%rbx,8), %xmm5
    
    /* Compute k-1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    subq $1, %rbx
    
    /* Load A[i,j,k-1] */
    movsd (%rdx,%rbx,8), %xmm6
    
    /* Now compute: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]) */
    movsd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    subsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    mulsd .L125(%rip), %xmm7
    
    /* 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]) */
    movsd %xmm3, %xmm8
    subsd %xmm0, %xmm8
    subsd %xmm0, %xmm8
    addsd %xmm4, %xmm8
    mulsd .L125(%rip), %xmm8
    
    /* 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]) */
    movsd %xmm5, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    mulsd .L125(%rip), %xmm9
    
    /* Sum all three terms and add A[i,j,k] */
    addsd %xmm7, %xmm8
    addsd %xmm9, %xmm8
    addsd %xmm0, %xmm8
    
    /* Store in B[i,j,k] */
    movq %r11, %rax
    imulq %r8, %rax
    addq %r12, %rax
    imulq %r8, %rax
    addq %r13, %rax
    movsd %xmm8, (%rcx,%rax,8)
    
    addq $1, %r13
    jmp .Lk_loop_1
    
.Lk_loop_1_end:
    addq $1, %r12
    jmp .Lj_loop_1
    
.Lj_loop_1_end:
    addq $1, %r11
    jmp .Li_loop_1
    
.Li_loop_1_end:
    
    /* Second half: compute A from B */
    movq $1, %r11           /* i = 1 */
    
.Li_loop_2:
    cmpq %r8, %r11
    jge .Li_loop_2_end
    
    movq $1, %r12           /* j = 1 */
    
.Lj_loop_2:
    cmpq %r8, %r12
    jge .Lj_loop_2_end
    
    movq $1, %r13           /* k = 1 */
    
.Lk_loop_2:
    cmpq %r8, %r13
    jge .Lk_loop_2_end
    
    /* Compute index for B[i,j,k]: (i*n + j)*n + k */
    movq %r11, %rax
    imulq %r8, %rax
    addq %r12, %rax
    imulq %r8, %rax
    addq %r13, %rax
    
    /* Load center value B[i,j,k] */
    movsd (%rcx,%rax,8), %xmm0
    
    /* Compute i+1 index */
    movq %r11, %rbx
    addq $1, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load B[i+1,j,k] */
    movsd (%rcx,%rbx,8), %xmm1
    
    /* Compute i-1 index */
    movq %r11, %rbx
    subq $1, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load B[i-1,j,k] */
    movsd (%rcx,%rbx,8), %xmm2
    
    /* Compute j+1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    addq $1, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load B[i,j+1,k] */
    movsd (%rcx,%rbx,8), %xmm3
    
    /* Compute j-1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    subq $1, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    
    /* Load B[i,j-1,k] */
    movsd (%rcx,%rbx,8), %xmm4
    
    /* Compute k+1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    addq $1, %rbx
    
    /* Load B[i,j,k+1] */
    movsd (%rcx,%rbx,8), %xmm5
    
    /* Compute k-1 index */
    movq %r11, %rbx
    imulq %r8, %rbx
    addq %r12, %rbx
    imulq %r8, %rbx
    addq %r13, %rbx
    subq $1, %rbx
    
    /* Load B[i,j,k-1] */
    movsd (%rcx,%rbx,8), %xmm6
    
    /* Now compute: 0.125 * (B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]) */
    movsd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    subsd %xmm0, %xmm7
    addsd %xmm2, %xmm7
    mulsd .L125(%rip), %xmm7
    
    /* 0.125 * (B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]) */
    movsd %xmm3, %xmm8
    subsd %xmm0, %xmm8
    subsd %xmm0, %xmm8
    addsd %xmm4, %xmm8
    mulsd .L125(%rip), %xmm8
    
    /* 0.125 * (B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]) */
    movsd %xmm5, %xmm9
    subsd %xmm0, %xmm9
    subsd %xmm0, %xmm9
    addsd %xmm6, %xmm9
    mulsd .L125(%rip), %xmm9
    
    /* Sum all three terms and add B[i,j,k] */
    addsd %xmm7, %xmm8
    addsd %xmm9, %xmm8
    addsd %xmm0, %xmm8
    
    /* Store in A[i,j,k] */
    movq %r11, %rax
    imulq %r8, %rax
    addq %r12, %rax
    imulq %r8, %rax
    addq %r13, %rax
    movsd %xmm8, (%rdx,%rax,8)
    
    addq $1, %r13
    jmp .Lk_loop_2
    
.Lk_loop_2_end:
    addq $1, %r12
    jmp .Lj_loop_2
    
.Lj_loop_2_end:
    addq $1, %r11
    jmp .Li_loop_2
    
.Li_loop_2_end:
    
    decq %r10
    jne .Ltstep_loop
    
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.L125:
    .double 0.125
