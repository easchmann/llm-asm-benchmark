.globl jacobi2d
.type jacobi2d, @function

#define ROW_STRIDE rbx    /* n * 8 bytes */
#define TSTEPS r12
#define N r13
#define A_BASE r14
#define B_BASE r15

#define CONST_0p2 xmm5

.section .text
.p2align 4

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments in callee-saved registers */
    movq %rdi, TSTEPS
    movq %rsi, N
    movq %rdx, A_BASE
    movq %rcx, B_BASE

    /* row_stride = n * 8 bytes */
    movq N, %rax
    shlq $3, %rax
    movq %rax, ROW_STRIDE

    /* Load constant 0.2 once (xmm5) */
    movsd .Ldouble_0p2(%rip), CONST_0p2

    /* t = 0 */
    xorl %r8d, %r8d
    jmp .Ltest_t

.Lloop_t:
    /* ---------- Phase 1: B = f(A) ---------- */
    movq $1, %r9              /* i = 1 */
    jmp .Ltest_i_B

.Lloop_i_B:
    /* Compute offsets for A rows */
    movq %r9, %rax
    imulq ROW_STRIDE, %rax    /* rax = i * row_stride */
    movq %rax, %rcx
    subq ROW_STRIDE, %rcx     /* rcx = (i-1)*row_stride */
    movq %rax, %rdx
    addq ROW_STRIDE, %rdx     /* rdx = (i+1)*row_stride */

    /* Pointers to A rows: A_base + offset */
    addq A_BASE, %rax         /* rax = A[i]   */
    addq A_BASE, %rcx         /* rcx = A[i-1] */
    addq A_BASE, %rdx         /* rdx = A[i+1] */

    /* Pointer to B row i */
    movq %r9, %rsi
    imulq ROW_STRIDE, %rsi
    addq B_BASE, %rsi         /* rsi = B[i]   */

    /* j = 1 */
    movq $1, %r10
    jmp .Ltest_j_B

.Lloop_j_B:
    /* compute offset = j*8 */
    movq %r10, %rdi
    shlq $3, %rdi

    /* Load A[i][j] */
    movsd (%rax,%rdi), %xmm0
    /* A[i][j-1] */
    movsd -8(%rax,%rdi), %xmm1
    /* A[i][j+1] */
    movsd 8(%rax,%rdi), %xmm2
    /* A[i-1][j] */
    movsd (%rcx,%rdi), %xmm3
    /* A[i+1][j] */
    movsd (%rdx,%rdi), %xmm4

    /* sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j] */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    /* B[i][j] = 0.2 * sum */
    mulsd CONST_0p2, %xmm0
    movsd %xmm0, (%rsi,%rdi)

    /* ++j */
    incq %r10
.Ltest_j_B:
    /* while j < n-1 */
    movq N, %rax
    decq %rax
    cmpq %rax, %r10
    jl .Lloop_j_B

    /* ++i */
    incq %r9
.Ltest_i_B:
    /* while i < n-1 */
    movq N, %rax
    decq %rax
    cmpq %rax, %r9
    jl .Lloop_i_B

    /* ---------- Phase 2: A = f(B) ---------- */
    movq $1, %r9              /* i = 1 */
    jmp .Ltest_i_A

.Lloop_i_A:
    /* Compute offsets for B rows */
    movq %r9, %rax
    imulq ROW_STRIDE, %rax
    movq %rax, %rcx
    subq ROW_STRIDE, %rcx     /* rcx = (i-1)*row_stride */
    movq %rax, %rdx
    addq ROW_STRIDE, %rdx     /* rdx = (i+1)*row_stride */

    /* Pointers to B rows */
    addq B_BASE, %rax         /* rax = B[i]   */
    addq B_BASE, %rcx         /* rcx = B[i-1] */
    addq B_BASE, %rdx         /* rdx = B[i+1] */

    /* Pointer to A row i */
    movq %r9, %rsi
    imulq ROW_STRIDE, %rsi
    addq A_BASE, %rsi         /* rsi = A[i]   */

    /* j = 1 */
    movq $1, %r10
    jmp .Ltest_j_A

.Lloop_j_A:
    /* compute offset = j*8 */
    movq %r10, %rdi
    shlq $3, %rdi

    /* Load B[i][j] */
    movsd (%rax,%rdi), %xmm0
    /* B[i][j-1] */
    movsd -8(%rax,%rdi), %xmm1
    /* B[i][j+1] */
    movsd 8(%rax,%rdi), %xmm2
    /* B[i-1][j] */
    movsd (%rcx,%rdi), %xmm3
    /* B[i+1][j] */
    movsd (%rdx,%rdi), %xmm4

    /* sum = B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j] */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    /* A[i][j] = 0.2 * sum */
    mulsd CONST_0p2, %xmm0
    movsd %xmm0, (%rsi,%rdi)

    /* ++j */
    incq %r10
.Ltest_j_A:
    movq N, %rax
    decq %rax
    cmpq %rax, %r10
    jl .Lloop_j_A

    /* ++i */
    incq %r9
.Ltest_i_A:
    movq N, %rax
    decq %rax
    cmpq %rax, %r9
    jl .Lloop_i_A

    /* ++t */
    incq %r8
.Ltest_t:
    cmpq TSTEPS, %r8
    jl .Lloop_t

    /* restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Ldouble_0p2:
    .double 0.2
.size jacobi2d, .-jacobi2d

.section .note.GNU-stack,"",@progbits
