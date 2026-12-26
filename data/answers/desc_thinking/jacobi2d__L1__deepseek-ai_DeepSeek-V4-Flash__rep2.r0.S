.text
.globl jacobi2d
.type jacobi2d, @function

/* 
void jacobi2d(long tsteps, long n, double *A, double *B)
- tsteps in %rdi
- n in %rsi
- A in %rdx
- B in %rcx
*/

jacobi2d:
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp          /* stack alignment (not strictly needed) */

    movq %rdi, %r15        /* tsteps -> r15 */
    movq %rsi, %r14        /* n -> r14 */
    movq %rdx, %r13        /* A -> r13 */
    movq %rcx, %r12        /* B -> r12 */

    /* We'll use rax, rbx, rcx, rdx, rsi, rdi as temps */
    /* num interior columns = n-2 */
    leaq -2(%r14), %rax    /* rax = n-2 */
    movq %rax, %rsi        /* interior width */

    /* loop over tsteps */
.Ltstep_loop:
    testq %r15, %r15
    jz .Ldone_all

    /* Step 1: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) */
    /* for i = 1 .. n-2 */
    movq $1, %rbx          /* i = 1 */
.Lrow_B:
    cmpq %r14, %rbx
    jge .Ldone_B

    /* compute index = i*n */
    movq %rbx, %rax
    imulq %r14, %rax       /* rax = i*n */
    addq %rax, %r13        /* A_row_base = A + i*n (but we need to restore) */
    addq %rax, %r12        /* B_row_base = B + i*n */

    /* for j = 1 .. n-2 */
    movq $1, %rcx          /* j = 1 */
.Lcol_B:
    cmpq %r14, %rcx
    jge .Lnext_row_B

    /* Load A[i][j] */
    movq %rcx, %rdx
    movsd (%r13,%rdx,8), %xmm0      /* A[i][j] */
    movsd -8(%r13,%rdx,8), %xmm1    /* A[i][j-1] */
    movsd 8(%r13,%rdx,8), %xmm2     /* A[i][j+1] */
    movsd (%r13,%rdx,8), %xmm3      /* A[i][j] again, but let's load row offsets */

    /* A[i+1][j] : row = i+1, offset = (i+1)*n + j */
    movq %rbx, %rax
    incq %rax
    imulq %r14, %rax
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm4      /* A[i+1][j] */

    /* A[i-1][j] : row = i-1 */
    movq %rbx, %rax
    decq %rax
    imulq %r14, %rax
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm5      /* A[i-1][j] */

    /* sum them */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm4, %xmm0
    addpd %xmm5, %xmm0

    /* multiply by 0.2 */
    movsd .Lconst, %xmm6
    mulsd %xmm6, %xmm0

    /* store to B[i][j] */
    movsd %xmm0, (%r12,%rdx,8)

    incq %rcx
    jmp .Lcol_B

.Lnext_row_B:
    /* restore A and B pointers (remove added row offset) */
    subq %r14, %r12        /* undo add n */
    subq %r14, %r13
    incq %rbx
    jmp .Lrow_B

.Ldone_B:
    /* Step 2: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) */
    movq $1, %rbx          /* i = 1 */
.Lrow_A:
    cmpq %r14, %rbx
    jge .Ldone_A

    movq %rbx, %rax
    imulq %r14, %rax
    addq %rax, %r13        /* A row base */
    addq %rax, %r12        /* B row base */

    movq $1, %rcx          /* j = 1 */
.Lcol_A:
    cmpq %r14, %rcx
    jge .Lnext_row_A

    /* Load B[i][j] */
    movsd (%r12,%rcx,8), %xmm0
    movsd -8(%r12,%rcx,8), %xmm1
    movsd 8(%r12,%rcx,8), %xmm2

    /* B[i+1][j] */
    movq %rbx, %rax
    incq %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r12,%rax,8), %xmm4

    /* B[i-1][j] */
    movq %rbx, %rax
    decq %rax
    imulq %r14, %rax
    addq %rcx, %rax
    movsd (%r12,%rax,8), %xmm5

    /* sum */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    addpd %xmm4, %xmm0
    addpd %xmm5, %xmm0

    movsd .Lconst, %xmm6
    mulsd %xmm6, %xmm0

    movsd %xmm0, (%r13,%rcx,8)

    incq %rcx
    jmp .Lcol_A

.Lnext_row_A:
    subq %r14, %r13
    subq %r14, %r12
    incq %rbx
    jmp .Lrow_A

.Ldone_A:
    decq %r15
    jmp .Ltstep_loop

.Ldone_all:
    /* restore and return */
    addq $8, %rsp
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
