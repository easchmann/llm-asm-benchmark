/* x86-64 assembly implementation of heat3d function
 * void heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

.globl heat3d
.type heat3d, @function

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Outer loop: repeat tsteps times */
    xorq %r10, %r10        /* r10 = tstep counter */
    
.Ltstep_loop:
    cmpq %r12, %r10
    jge .Ldone
    
    /* First pass: B <- f(A) */
    /* Loop over interior points (i, j, k) where 1 <= i,j,k <= n-2 */
    movq $1, %r8           /* i = 1 */
    
.Li_loop:
    movq %r13, %rax
    subq $1, %rax          /* rax = n-1 */
    cmpq %rax, %r8
    jge .Li_loop_end
    
    movq $1, %r9           /* j = 1 */
    
.Lj_loop:
    cmpq %rax, %r9
    jge .Lj_loop_end
    
    movq $1, %rcx          /* k = 1 */
    
.Lk_loop:
    cmpq %rax, %rcx
    jge .Lk_loop_end
    
    /* Compute index: (i*n + j)*n + k */
    movq %r8, %rbx
    imulq %r13, %rbx       /* rbx = i*n */
    addq %r9, %rbx         /* rbx = i*n + j */
    imulq %r13, %rbx       /* rbx = (i*n + j)*n */
    addq %rcx, %rbx        /* rbx = (i*n + j)*n + k */
    
    /* Load A[i][j][k] */
    movsd (%r14, %rbx, 8), %xmm1
    
    /* Load A[i+1][j][k] */
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    /* Load A[i-1][j][k] */
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r14, %rax, 8), %xmm3
    
    /* Load A[i][j+1][k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r14, %rax, 8), %xmm4
    
    /* Load A[i][j-1][k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r14, %rax, 8), %xmm5
    
    /* Load A[i][j][k+1] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    addq $1, %rax
    movsd (%r14, %rax, 8), %xmm6
    
    /* Load A[i][j][k-1] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    subq $1, %rax
    movsd (%r14, %rax, 8), %xmm7
    
    /* Compute: A[i][j][k] + 0.125 * (diff_i + diff_j + diff_k) */
    /* diff_i = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k] */
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0    /* xmm0 = 2*A[i][j][k] */
    addsd %xmm3, %xmm2    /* xmm2 = A[i+1] + A[i-1] */
    subsd %xmm0, %xmm2    /* xmm2 = A[i+1] + A[i-1] - 2*A[i] */
    
    /* diff_j = A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k] */
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0    /* xmm0 = 2*A[i][j][k] */
    addsd %xmm5, %xmm4    /* xmm4 = A[j+1] + A[j-1] */
    subsd %xmm0, %xmm4    /* xmm4 = A[j+1] + A[j-1] - 2*A[j] */
    
    /* diff_k = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1] */
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0    /* xmm0 = 2*A[i][j][k] */
    addsd %xmm7, %xmm6    /* xmm6 = A[k+1] + A[k-1] */
    subsd %xmm0, %xmm6    /* xmm6 = A[k+1] + A[k-1] - 2*A[k] */
    
    /* Sum the three differences */
    addsd %xmm4, %xmm2    /* xmm2 = diff_i + diff_j */
    addsd %xmm6, %xmm2    /* xmm2 = diff_i + diff_j + diff_k */
    
    /* Multiply by 0.125 */
    movsd .Lconst_0125(%rip), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Add to A[i][j][k] */
    addsd %xmm1, %xmm2
    
    /* Store in B[i][j][k] */
    movsd %xmm2, (%r15, %rbx, 8)
    
    addq $1, %rcx
    jmp .Lk_loop
    
.Lk_loop_end:
    addq $1, %r9
    jmp .Lj_loop
    
.Lj_loop_end:
    addq $1, %r8
    jmp .Li_loop
    
.Li_loop_end:
    
    /* Second pass: A <- f(B) */
    movq $1, %r8           /* i = 1 */
    
.Li_loop2:
    movq %r13, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .Li_loop2_end
    
    movq $1, %r9           /* j = 1 */
    
.Lj_loop2:
    cmpq %rax, %r9
    jge .Lj_loop2_end
    
    movq $1, %rcx          /* k = 1 */
    
.Lk_loop2:
    cmpq %rax, %rcx
    jge .Lk_loop2_end
    
    /* Compute index: (i*n + j)*n + k */
    movq %r8, %rbx
    imulq %r13, %rbx
    addq %r9, %rbx
    imulq %r13, %rbx
    addq %rcx, %rbx
    
    /* Load B[i][j][k] */
    movsd (%r15, %rbx, 8), %xmm1
    
    /* Load B[i+1][j][k] */
    movq %r8, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15, %rax, 8), %xmm2
    
    /* Load B[i-1][j][k] */
    movq %r8, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15, %rax, 8), %xmm3
    
    /* Load B[i][j+1][k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    addq $1, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15, %rax, 8), %xmm4
    
    /* Load B[i][j-1][k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    subq $1, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15, %rax, 8), %xmm5
    
    /* Load B[i][j][k+1] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    addq $1, %rax
    movsd (%r15, %rax, 8), %xmm6
    
    /* Load B[i][j][k-1] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    subq $1, %rax
    movsd (%r15, %rax, 8), %xmm7
    
    /* Same computation as first pass */
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm3, %xmm2
    subsd %xmm0, %xmm2
    
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm5, %xmm4
    subsd %xmm0, %xmm4
    
    movsd %xmm1, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm7, %xmm6
    subsd %xmm0, %xmm6
    
    addsd %xmm4, %xmm2
    addsd %xmm6, %xmm2
    
    movsd .Lconst_0125(%rip), %xmm0
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    
    /* Store in A[i][j][k] */
    movsd %xmm2, (%r14, %rbx, 8)
    
    addq $1, %rcx
    jmp .Lk_loop2
    
.Lk_loop2_end:
    addq $1, %r9
    jmp .Lj_loop2
    
.Lj_loop2_end:
    addq $1, %r8
    jmp .Li_loop2
    
.Li_loop2_end:
    
    addq $1, %r10
    jmp .Ltstep_loop
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.Lconst_0125:
    .double 0.125
