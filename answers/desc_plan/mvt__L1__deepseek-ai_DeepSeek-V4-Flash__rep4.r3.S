/* mvt.s - Matrix-vector multiply with transpose */
    .text
    .globl mvt

/* void mvt(long n, double *x1, double *x2, 
 *          const double *y_1, const double *y_2, const double *A)
 * rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 */

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* rbx = n */
    movq    %r9, %r14           /* r14 = A */
    
    /* Save y_1 and y_2 in callee-saved regs */
    movq    %rcx, %r15          /* r15 = y_1 */
    movq    %r8, %r13           /* r13 = y_2 */
    
    /* Compute n*8 in r12 */
    movq    %rbx, %r12
    shlq    $3, %r12            /* r12 = n*8 */

    /* ============ Phase 1: Row-wise (x1 update) ============ */
    xorl    %r8d, %r8d          /* r8 = row index i */
.Lrow_outer:
    cmpq    %rbx, %r8
    jge     .Lcol_phase

    /* Row base = A + i*n*8 */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r14, %rax          /* rax = A + i*n*8 */
    movq    %rax, %r9           /* r9 = row base */

    vxorpd  %ymm0, %ymm0, %ymm0  /* accumulator = 0 */

    xorl    %ecx, %ecx          /* j = 0 */

    /* Vector loop: process 8 at a time */
    cmpl    $8, %ebx
    jl      .Lrow_scalar

    movq    %rbx, %rax
    andq    $-8, %rax           /* rax = n - n%8 */
    movq    %rax, %r10          /* r10 = vector bound */

.Lrow_vec:
    cmpq    %r10, %rcx
    jge     .Lrow_scalar

    vmovupd (%r9,%rcx,8), %ymm1     /* A[i*n + j..j+7] */
    vmovupd (%r15,%rcx,8), %ymm2    /* y_1[j..j+7] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $8, %rcx
    jmp     .Lrow_vec

.Lrow_scalar:
    cmpq    %rbx, %rcx
    jge     .Lrow_reduce

.Lrow_scalar_loop:
    movsd   (%r9,%rcx,8), %xmm1     /* A[i*n + j] */
    movsd   (%r15,%rcx,8), %xmm2    /* y_1[j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lrow_scalar_loop

.Lrow_reduce:
    /* Horizontal sum of ymm0 = xmm0[0] + xmm0[1] + xmm1[0] + xmm1[1] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    
    /* Now xmm0 = [a+b, c+d, 0, 0] where a,b,c,d are the 4 elements */
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0 = [a+b+c+d, a+b+c+d] */
    vmovsd  %xmm0, %xmm0, %xmm0   /* keep low 64 bits */

    /* x1[i] += sum */
    movsd   (%rsi,%r8,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%r8,8)

    incq    %r8
    jmp     .Lrow_outer

    /* ============ Phase 2: Column-wise (x2 update) ============ */
.Lcol_phase:
    xorl    %r8d, %r8d          /* r8 = column index */

.Lcol_outer:
    cmpq    %rbx, %r8
    jge     .Ldone

    vxorpd  %xmm0, %xmm0, %xmm0  /* accumulator = 0 */

    xorl    %ecx, %ecx          /* j = 0 */

.Lcol_inner:
    cmpq    %rbx, %rcx
    jge     .Lcol_finish

    /* A[j*n + i] = A + j*n*8 + i*8 */
    movq    %rcx, %rax
    imulq   %r12, %rax          /* j*n*8 */
    addq    %r8, %rax           /* + i */
    shlq    $3, %rax            /* *8 for double */
    movsd   (%r14,%rax), %xmm1  /* A[j*n + i] */

    movsd   (%r13,%rcx,8), %xmm2 /* y_2[j] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lcol_inner

.Lcol_finish:
    /* x2[i] += sum */
    movsd   (%rdx,%r8,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r8,8)

    incq    %r8
    jmp     .Lcol_outer

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
