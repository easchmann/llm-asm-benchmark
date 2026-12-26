.text
.globl jacobi2d
.type jacobi2d, @function

/*
void jacobi2d(long tsteps, long n, double *A, double *B)
- tsteps in %rdi
- n in %rsi
- A in %rdx
- B in %rcx
Row-major: element (i,j) at A[i*n + j]
*/

jacobi2d:
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $24, %rsp          /* align stack */

    movq %rdi, %r15        /* tsteps = r15 */
    movq %rsi, %r14        /* n = r14 */
    movq %rdx, %r13        /* A = r13 */
    movq %rcx, %r12        /* B = r12 */

    /* Precompute interior width = n-2 */
    leaq -2(%r14), %rax
    movq %rax, -8(%rbp)    /* save interior_width */

    /* Loop over tsteps */
.Ltstep_loop:
    testq %r15, %r15
    jz .Ldone_all

    /* Step 1: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
       for i = 1..n-2, j = 1..n-2 */
    movq $1, %rbx          /* i = 1 */
.Lrow_B:
    cmpq %r14, %rbx
    jge .Ldone_B

    /* Compute row offsets */
    movq %rbx, %rax
    imulq %r14, %rax       /* row_offset = i*n */
    
    /* A[i-1][*] offset = (i-1)*n = row_offset - n */
    movq %rax, %rdx
    subq %r14, %rdx        /* rdx = (i-1)*n */
    
    /* A[i][*] offset = row_offset */
    /* A[i+1][*] offset = row_offset + n */
    movq %rax, %rsi
    addq %r14, %rsi        /* rsi = (i+1)*n */

    /* Process j = 1..n-2 */
    movq $1, %rcx          /* j = 1 */
.Lcol_B:
    cmpq %r14, %rcx
    jge .Lnext_row_B

    /* Load A[i][j], A[i][j-1], A[i][j+1] */
    movq %rcx, %rax
    movsd (%r13,%rax,8), %xmm0      /* A[i][j] */
    movsd -8(%r13,%rax,8), %xmm1    /* A[i][j-1] */
    movsd 8(%r13,%rax,8), %xmm2     /* A[i][j+1] */
    
    /* Compute A[i+1][j] = A[(i+1)*n + j] */
    movq %rsi, %rdx
    addq %rcx, %rdx
    movsd (%r13,%rdx,8), %xmm3      /* A[i+1][j] */
    
    /* Compute A[i-1][j] = A[(i-1)*n + j] */
    movq %rbx, %rax
    decq %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm4      /* A[i-1][j] */

    /* Sum all five values */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    /* Multiply by 0.2 */
    mulsd .Lconst(%rip), %xmm0
    
    /* Store to B[i][j] */
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r12,%rax,8)

    incq %rcx
    jmp .Lcol_B

.Lnext_row_B:
    incq %rbx
    jmp .Lrow_B

.Ldone_B:
    /* Step 2: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
       for i = 1..n-2, j = 1..n-2 */
    movq $1, %rbx          /* i = 1 */
.Lrow_A:
    cmpq %r14, %rbx
    jge .Ldone_A

    movq $1, %rcx          /* j = 1 */
.Lcol_A:
    cmpq %r14, %rcx
    jge .Lnext_row_A

    /* Load B[i][j], B[i][j-1], B[i][j+1] */
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r12,%rax,8), %xmm0      /* B[i][j] */
    movsd -8(%r12,%rax,8), %xmm1    /* B[i][j-1] */
    movsd 8(%r12,%rax,8), %xmm2     /* B[i][j+1] */
    
    /* B[i+1][j] */
    movq %rbx, %rax
    incq %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r12,%rax,8), %xmm3
    
    /* B[i-1][j] */
    movq %rbx, %rax
    decq %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r12,%rax,8), %xmm4

    /* Sum */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    /* Multiply by 0.2 */
    mulsd .Lconst(%rip), %xmm0
    
    /* Store to A[i][j] */
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r13,%rax,8)

    incq %rcx
    jmp .Lcol_A

.Lnext_row_A:
    incq %rbx
    jmp .Lrow_A

.Ldone_A:
    decq %r15
    jmp .Ltstep_loop

.Ldone_all:
    addq $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lconst:
    .double 0.2
