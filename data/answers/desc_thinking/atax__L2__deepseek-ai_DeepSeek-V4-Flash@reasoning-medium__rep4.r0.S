.text
.globl atax
.type atax, @function

/* atax:
   void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   Computes y = A^T (A x) for an m x n row-major matrix A.
   tmp is used as scratch for the intermediate vector A x.
*/
atax:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers for persistence */
    movq %rdi, %rbx   /* m */
    movq %rsi, %rbp   /* n */
    movq %rdx, %r12   /* A */
    movq %rcx, %r13   /* x */
    movq %r8,  %r14   /* y */
    movq %r9,  %r15   /* tmp */

    /* ============ Step 1: compute tmp = A * x ============ */
    xorl %edi, %edi              /* i = 0 */
.Ltmp_loop:
    cmpq %rbx, %rdi
    jge .Ltmp_done

    /* row_ptr = A + i*n*8 */
    movq %rdi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %rsi

    vxorpd %ymm0, %ymm0, %ymm0   /* sum = 0 */

    xorl %edx, %edx              /* j = 0 */
    movq %rbp, %rcx
    andq $-4, %rcx               /* n_aligned = n & ~3 */
    testq %rcx, %rcx
    jz .Ltmp_scalar

.Ltmp_vec:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%r13,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .Ltmp_vec

    /* Reduce ymm0 to a scalar in xmm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    /* Scalar tail */
    movq %rbp, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Ltmp_store

.Ltmp_scalar_tail:
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd (%r13,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jnz .Ltmp_scalar_tail
    jmp .Ltmp_store

.Ltmp_scalar:
    /* n < 4: process all elements scalar */
    movq %rbp, %rcx
.Ltmp_scalar_loop:
    testq %rcx, %rcx
    jz .Ltmp_store
    vmovsd (%rsi,%rdx,8), %xmm1
    vmovsd (%r13,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jmp .Ltmp_scalar_loop

.Ltmp_store:
    vmovsd %xmm0, (%r15,%rdi,8)   /* tmp[i] = sum */
    incq %rdi
    jmp .Ltmp_loop
.Ltmp_done:

    /* ============ Zero y ============ */
    xorl %edi, %edi
    movq %rbp, %rcx
    andq $-4, %rcx
    testq %rcx, %rcx
    jz .Lzero_scalar

.Lzero_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdi,8)
    addq $4, %rdi
    cmpq %rcx, %rdi
    jl .Lzero_vec

.Lzero_scalar:
    cmpq %rbp, %rdi
    jge .Lzero_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rdi,8)
    incq %rdi
    jmp .Lzero_scalar
.Lzero_done:

    /* ============ Step 2: compute y = A^T * tmp ============
       y += tmp[i] * row_i(A) for i = 0 .. m-1 */
    xorl %edi, %edi              /* i = 0 */
.Ly_loop:
    cmpq %rbx, %rdi
    jge .Ly_done

    /* tmp[i] broadcast to ymm2 */
    vmovsd (%r15,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* row_ptr = A + i*n*8 */
    movq %rdi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %rsi

    /* j loop */
    xorl %edx, %edx
    movq %rbp, %rcx
    andq $-4, %rcx
    testq %rcx, %rcx
    jz .Ly_scalar

.Ly_vec:
    vmovupd (%r14,%rdx,8), %ymm0   /* y[j..j+3] */
    vmovupd (%rsi,%rdx,8), %ymm1   /* A[i,j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm1     /* tmp[i] * A */
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rcx, %rdx
    jl .Ly_vec

.Ly_scalar:
    cmpq %rbp, %rdx
    jge .Ly_next_i
    vmovsd (%r14,%rdx,8), %xmm0
    vmovsd (%rsi,%rdx,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rdx,8)
    incq %rdx
    jmp .Ly_scalar

.Ly_next_i:
    incq %rdi
    jmp .Ly_loop
.Ly_done:

    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
