/* x86-64 AT&T syntax, System V calling convention */
.globl jacobi2d
.text

jacobi2d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
       %rdi = tsteps
       %rsi = n
       %rdx = A
       %rcx = B
    */

    /* Check if n <= 3 or tsteps <= 0 */
    cmpq $3, %rsi
    jle .Ldone
    cmpq $0, %rdi
    jle .Ldone

    /* Compute row stride in bytes = n * 8 */
    leaq (%rsi,%rsi,8), %r12      /* n * 9 */
    shlq $3, %r12                  /* n * 72 - not correct, fix */
    /* Actually we need n * 8 */
    movq %rsi, %r12
    shlq $3, %r12                  /* row_stride = n * 8 */

    /* Number of interior rows = n - 2 */
    movq %rsi, %r13
    subq $2, %r13

    /* Number of interior cols = n - 2 */
    movq %rsi, %r14
    subq $2, %r14

    /* Loop over tsteps */
    movq %rdi, %r15               /* tstep counter */

.Ltstep:
    /* Compute A -> B */
    /* First interior row: i=1 */
    leaq (%rdx), %rax              /* A row 0 (not used in interior computation except via neighbor) */
    leaq (%rcx), %rbx              /* B row 0 */

    /* For each interior row i=1 .. n-2 */
    movq $1, %r8                   /* i = 1 */

.Lrow_AB:
    /* Compute pointer to A[i][0] */
    movq %rdx, %r9
    imulq %r12, %r8, %r10
    addq %r10, %r9                 /* A + i*row_stride */

    /* Compute pointer to B[i][0] */
    movq %rcx, %r11
    imulq %r12, %r8, %r10
    addq %r10, %r11                /* B + i*row_stride */

    /* For each interior col j=1 .. n-2 */
    movq $1, %r9                   /* j = 1 */

.Lcol_AB:
    /* Load A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j] */
    movq %r8, %r10
    imulq %r12, %r10
    addq %r9, %r10                 /* offset for A[i][j] */
    movq (%rdx,%r10,8), %xmm0      /* A[i][j] */

    movq %r10, %r11
    subq $1, %r11
    movq (%rdx,%r11,8), %xmm1      /* A[i][j-1] */

    movq %r10, %r11
    addq $1, %r11
    movq (%rdx,%r11,8), %xmm2      /* A[i][j+1] */

    movq %r10, %r11
    subq %r12, %r11
    movq (%rdx,%r11,8), %xmm3      /* A[i-1][j] */

    movq %r10, %r11
    addq %r12, %r11
    movq (%rdx,%r11,8), %xmm4      /* A[i+1][j] */

    /* Compute sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j] */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0

    /* Multiply by 0.2 */
    movsd .Lf20(%rip), %xmm5
    mulsd %xmm5, %xmm0

    /* Store to B[i][j] */
    movq %r8, %r10
    imulq %r12, %r10
    addq %r9, %r10
    movq %xmm0, (%rcx,%r10,8)

    incq %r9
    cmpq %r14, %r9
    jl .Lcol_AB   /* j < n-2 (since j runs 1..n-2) */

    incq %r8
    cmpq %r13, %r8
    jl .Lrow_AB   /* i < n-2 (since i runs 1..n-2) */

    /* Now B -> A */
    /* For each interior row i=1 .. n-2 */
    movq $1, %r8

.Lrow_BA:
    movq %rcx, %r9
    imulq %r12, %r8, %r10
    addq %r10, %r9                 /* B + i*row_stride */

    movq %rdx, %r11
    imulq %r12, %r8, %r10
    addq %r10, %r11                /* A + i*row_stride */

    movq $1, %r9                   /* j = 1 */

.Lcol_BA:
    /* Load B[i][j], B[i][j-1], B[i][j+1], B[i-1][j], B[i+1][j] */
    movq %r8, %r10
    imulq %r12, %r10
    addq %r9, %r10                 /* offset for B[i][j] */
    movq (%rcx,%r10,8), %xmm0

    movq %r10, %r11
    subq $1, %r11
    movq (%rcx,%r11,8), %xmm1

    movq %r10, %r11
    addq $1, %r11
    movq (%rcx,%r11,8), %xmm2

    movq %r10, %r11
    subq %r12, %r11
    movq (%rcx,%r11,8), %xmm3

    movq %r10, %r11
    addq %r12, %r11
    movq (%rcx,%r11,8), %xmm4

    /* Sum and scale */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm3, %xmm0
    addpd %xmm4, %xmm0

    movsd .Lf20(%rip), %xmm5
    mulsd %xmm5, %xmm0

    /* Store to A[i][j] */
    movq %r8, %r10
    imulq %r12, %r10
    addq %r9, %r10
    movq %xmm0, (%rdx,%r10,8)

    incq %r9
    cmpq %r14, %r9
    jl .Lcol_BA

    incq %r8
    cmpq %r13, %r8
    jl .Lrow_BA

    /* Decrement tsteps */
    decq %r15
    jnz .Ltstep

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lf20:
    .double 0.2
