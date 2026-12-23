/* jacobi2d: x86-64 AT&T syntax, System V */
    .text
.globl jacobi2d
.type jacobi2d,@function
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx            /* tsteps */
    movq %rsi, %rbp            /* n */
    movq %rdx, %r12            /* A */
    movq %rcx, %r13            /* B */
    leaq (,%rsi,8), %r14       /* row stride in bytes */
    leaq -2(%rsi), %r15        /* number of interior rows/cols */

    movsd .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter_loop:

    /* ----- B update: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j]) */
    movq %r15, %rcx            /* row count */
    leaq (%r12,%r14), %r8      /* A row i */
    movq %r12, %r9             /* A row i-1 */
    leaq (%r12,%r14,2), %r10   /* A row i+1 */
    leaq (%r13,%r14), %r11     /* B row i */

.LB_row_loop:
    /* scalar j = 1 */
    movsd 8(%r8), %xmm0
    addsd 0(%r8), %xmm0
    addsd 16(%r8), %xmm0
    addsd 8(%r9), %xmm0
    addsd 8(%r10), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)

    /* process j = 2 .. cnt */
    leaq 16(%r8), %rdi         /* current source pointer, column 2 */
    leaq -16(%r8,%r14), %rsi   /* last interior column */

    cmpq $5, %r15
    jl .LB_skip_vector
    leaq -40(%r8,%r14), %rdx   /* last start that can use a 4-wide vector */

.LB_vector_loop:
    cmpq %rdx, %rdi
    ja .LB_done_vector

    movq %rdi, %rax
    subq %r8, %rax

    vmovupd (%rdi), %ymm0
    vmovupd -8(%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vmovupd (%r10,%rax), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)

    addq $32, %rdi
    jmp .LB_vector_loop
.LB_done_vector:

.LB_skip_vector:
.LB_scalar_loop:
    cmpq %rsi, %rdi
    ja .LB_done_scalar

    movq %rdi, %rax
    subq %r8, %rax

    movsd (%rdi), %xmm0
    movsd -8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r9,%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r10,%rax), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11,%rax)

    addq $8, %rdi
    jmp .LB_scalar_loop
.LB_done_scalar:

    addq %r14, %r8
    addq %r14, %r9
    addq %r14, %r10
    addq %r14, %r11
    decq %rcx
    jnz .LB_row_loop

    /* ----- A update: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i-1][j]+B[i+1][j]) */
    movq %r15, %rcx
    leaq (%r13,%r14), %r8      /* B row i */
    movq %r13, %r9             /* B row i-1 */
    leaq (%r13,%r14,2), %r10   /* B row i+1 */
    leaq (%r12,%r14), %r11     /* A row i */

.LA_row_loop:
    /* scalar j = 1 */
    movsd 8(%r8), %xmm0
    addsd 0(%r8), %xmm0
    addsd 16(%r8), %xmm0
    addsd 8(%r9), %xmm0
    addsd 8(%r10), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)

    leaq 16(%r8), %rdi
    leaq -16(%r8,%r14), %rsi

    cmpq $5, %r15
    jl .LA_skip_vector
    leaq -40(%r8,%r14), %rdx

.LA_vector_loop:
    cmpq %rdx, %rdi
    ja .LA_done_vector

    movq %rdi, %rax
    subq %r8, %rax

    vmovupd (%rdi), %ymm0
    vmovupd -8(%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vmovupd (%r10,%rax), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)

    addq $32, %rdi
    jmp .LA_vector_loop
.LA_done_vector:

.LA_skip_vector:
.LA_scalar_loop:
    cmpq %rsi, %rdi
    ja .LA_done_scalar

    movq %rdi, %rax
    subq %r8, %rax

    movsd (%rdi), %xmm0
    movsd -8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r9,%rax), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r10,%rax), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r11,%rax)

    addq $8, %rdi
    jmp .LA_scalar_loop
.LA_done_scalar:

    addq %r14, %r8
    addq %r14, %r9
    addq %r14, %r10
    addq %r14, %r11
    decq %rcx
    jnz .LA_row_loop

    decq %rbx
    jnz .Louter_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
jacobi2d_end:

.section .rodata
.align 8
.LC0:
    .double 0.2
.size jacobi2d, jacobi2d_end - jacobi2d
