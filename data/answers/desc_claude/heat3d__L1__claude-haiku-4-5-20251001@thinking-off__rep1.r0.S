/* x86-64 assembly implementation of heat3d function
 * void heat3d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

.globl heat3d
.type heat3d, @function

heat3d:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Arguments */
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq %rdi, %r12        /* r12 = tsteps */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    
    /* Check if n <= 2 (no interior elements) */
    cmpq $3, %r13
    jl .Ldone
    
    /* Precompute n*n for indexing */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx        /* rbx = n*n */
    
    /* Precompute 8*n and 8*n*n for byte offsets */
    movq %r13, %rax
    shlq $3, %rax          /* rax = 8*n */
    movq %rax, %r8         /* r8 = 8*n */
    
    movq %rbx, %rax
    shlq $3, %rax          /* rax = 8*n*n */
    movq %rax, %r9         /* r9 = 8*n*n */
    
    /* Load constant 0.125 into xmm register for use */
    movsd .Lconst_0125(%rip), %xmm0
    
    /* Outer loop: repeat tsteps times */
    xorq %r10, %r10        /* r10 = tstep counter */
    
.Ltstep_loop:
    cmpq %r12, %r10
    jge .Ldone
    
    /* First pass: B <- f(A) */
    /* Loop over interior points (i, j, k) where 1 <= i,j,k <= n-2 */
    movq $1, %rax          /* i = 1 */
    
.Li_loop:
    cmpq %r13, %rax
    jge .Li_loop_end
    subq $1, %rcx          /* check i <= n-2 */
    cmpq %rax, %r13
    addq $1, %rcx
    jle .Li_loop_end
    
    movq $1, %rbx          /* j = 1 */
    
.Lj_loop:
    cmpq %r13, %rbx
    jge .Lj_loop_end
    movq %r13, %r11
    subq $1, %r11
    cmpq %rbx, %r11
    jl .Lj_loop_end
    
    movq $1, %rcx          /* k = 1 */
    
.Lk_loop:
    movq %r13, %r11
    subq $1, %r11
    cmpq %rcx, %r11
    jl .Lk_loop_end
    
    /* Load A[i][j][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rcx, %r11
    movsd (%r14, %r11, 8), %xmm1  /* xmm1 = A[i][j][k] */
    movsd %xmm1, %xmm2             /* xmm2 = A[i][j][k] */
    
    /* Load A[i+1][j][k] */
    movq %rax, %r11
    addq $1, %r11
    imulq %rbx, %r11
    addq %rbx, %r11        /* undo multiplication, add n*n */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rbx, %r11
    movsd (%r14, %r11, 8), %xmm3
    /* Corrected index calculation */
    movq %rax, %r11
    addq $1, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd (%r14, %r11, 8), %xmm3  /* xmm3 = A[i+1][j][k] */
    
    /* Load A[i-1][j][k] */
    movq %rax, %r11
    subq $1, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd (%r14, %r11, 8), %xmm4  /* xmm4 = A[i-1][j][k] */
    
    /* Load A[i][j+1][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd (%r14, %r11, 8), %xmm5  /* xmm5 = A[i][j+1][k] */
    
    /* Load A[i][j-1][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    subq %r8, %r11
    addq %rcx, %r11
    movsd (%r14, %r11, 8), %xmm6  /* xmm6 = A[i][j-1][k] */
    
    /* Load A[i][j][k+1] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq $1, %rcx
    movsd (%r14, %r11, 8), %xmm7  /* xmm7 = A[i][j][k+1] */
    subq $1, %rcx
    
    /* Load A[i][j][k-1] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    subq $1, %rcx
    movsd (%r14, %r11, 8), %xmm8  /* xmm8 = A[i][j][k-1] */
    addq $1, %rcx
    
    /* Compute diffusion term */
    addsd %xmm3, %xmm4    /* xmm4 = A[i+1][j][k] + A[i-1][j][k] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*A[i][j][k] */
    subsd %xmm3, %xmm4    /* xmm4 = A[i+1][j][k] + A[i-1][j][k] - 2*A[i][j][k] */
    
    addsd %xmm5, %xmm6    /* xmm6 = A[i][j+1][k] + A[i][j-1][k] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*A[i][j][k] */
    subsd %xmm3, %xmm6    /* xmm6 = A[i][j+1][k] + A[i][j-1][k] - 2*A[i][j][k] */
    
    addsd %xmm7, %xmm8    /* xmm8 = A[i][j][k+1] + A[i][j][k-1] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*A[i][j][k] */
    subsd %xmm3, %xmm8    /* xmm8 = A[i][j][k+1] + A[i][j][k-1] - 2*A[i][j][k] */
    
    /* Scale by 0.125 and sum */
    mulsd %xmm0, %xmm4
    mulsd %xmm0, %xmm6
    mulsd %xmm0, %xmm8
    addsd %xmm4, %xmm6
    addsd %xmm8, %xmm6    /* xmm6 = sum of diffusion terms * 0.125 */
    
    /* B[i][j][k] = A[i][j][k] + diffusion */
    addsd %xmm1, %xmm6
    
    /* Store result in B[i][j][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd %xmm6, (%r15, %r11, 8)
    
    addq $1, %rcx
    jmp .Lk_loop
    
.Lk_loop_end:
    addq $1, %rbx
    jmp .Lj_loop
    
.Lj_loop_end:
    addq $1, %rax
    jmp .Li_loop
    
.Li_loop_end:
    
    /* Second pass: A <- f(B) - similar loop but with A and B swapped */
    movq $1, %rax          /* i = 1 */
    
.Li_loop2:
    cmpq %r13, %rax
    jge .Li_loop2_end
    movq %r13, %r11
    subq $1, %r11
    cmpq %rax, %r11
    jl .Li_loop2_end
    
    movq $1, %rbx          /* j = 1 */
    
.Lj_loop2:
    movq %r13, %r11
    subq $1, %r11
    cmpq %rbx, %r11
    jl .Lj_loop2_end
    
    movq $1, %rcx          /* k = 1 */
    
.Lk_loop2:
    movq %r13, %r11
    subq $1, %r11
    cmpq %rcx, %r11
    jl .Lk_loop2_end
    
    /* Load B[i][j][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rcx, %r11
    movsd (%r15, %r11, 8), %xmm1  /* xmm1 = B[i][j][k] */
    movsd %xmm1, %xmm2             /* xmm2 = B[i][j][k] */
    
    /* Load B[i+1][j][k] */
    movq %rax, %r11
    addq $1, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd (%r15, %r11, 8), %xmm3  /* xmm3 = B[i+1][j][k] */
    
    /* Load B[i-1][j][k] */
    movq %rax, %r11
    subq $1, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd (%r15, %r11, 8), %xmm4  /* xmm4 = B[i-1][j][k] */
    
    /* Load B[i][j+1][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %r8, %r11
    addq %rcx, %r11
    movsd (%r15, %r11, 8), %xmm5  /* xmm5 = B[i][j+1][k] */
    
    /* Load B[i][j-1][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    subq %r8, %r11
    addq %rcx, %r11
    movsd (%r15, %r11, 8), %xmm6  /* xmm6 = B[i][j-1][k] */
    
    /* Load B[i][j][k+1] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq $1, %rcx
    movsd (%r15, %r11, 8), %xmm7  /* xmm7 = B[i][j][k+1] */
    subq $1, %rcx
    
    /* Load B[i][j][k-1] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    subq $1, %rcx
    movsd (%r15, %r11, 8), %xmm8  /* xmm8 = B[i][j][k-1] */
    addq $1, %rcx
    
    /* Compute diffusion term (same as before) */
    addsd %xmm3, %xmm4    /* xmm4 = B[i+1][j][k] + B[i-1][j][k] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*B[i][j][k] */
    subsd %xmm3, %xmm4    /* xmm4 -= 2*B[i][j][k] */
    
    addsd %xmm5, %xmm6    /* xmm6 = B[i][j+1][k] + B[i][j-1][k] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*B[i][j][k] */
    subsd %xmm3, %xmm6    /* xmm6 -= 2*B[i][j][k] */
    
    addsd %xmm7, %xmm8    /* xmm8 = B[i][j][k+1] + B[i][j][k-1] */
    movsd %xmm2, %xmm3
    addsd %xmm3, %xmm3    /* xmm3 = 2*B[i][j][k] */
    subsd %xmm3, %xmm8    /* xmm8 -= 2*B[i][j][k] */
    
    /* Scale by 0.125 and sum */
    mulsd %xmm0, %xmm4
    mulsd %xmm0, %xmm6
    mulsd %xmm0, %xmm8
    addsd %xmm4, %xmm6
    addsd %xmm8, %xmm6    /* xmm6 = sum of diffusion terms * 0.125 */
    
    /* A[i][j][k] = B[i][j][k] + diffusion */
    addsd %xmm1, %xmm6
    
    /* Store result in A[i][j][k] */
    movq %rax, %r11
    imulq %rbx, %r11
    addq %rbx, %r11
    addq %rcx, %r11
    movsd %xmm6, (%r14, %r11, 8)
    
    addq $1, %rcx
    jmp .Lk_loop2
    
.Lk_loop2_end:
    addq $1, %rbx
    jmp .Lj_loop2
    
.Lj_loop2_end:
    addq $1, %rax
    jmp .Li_loop2
    
.Li_loop2_end:
    
    addq $1, %r10
    jmp .Ltstep_loop
    
.Ldone:
    /* Epilogue */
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
