/* call-id: 342481 */
/* void tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
 *   X = factor * L^T * X,  L unit lower triangular (dim x dim, column-major),
 *   X is dim x cols, column-major.
 *
 * Args: rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
 *
 * Math:  y(i) = X(i,j) + sum_{k=i+1}^{dim-1} L(k,i) * X(k,j)
 * Column i of L below the diagonal is contiguous, and X(k,j) for k > i is
 * contiguous, so each output element is one dot product.  Processing i in
 * increasing order is safe in place: step i' only reads indices > i' > i, so
 * the already-finished (and already scaled) element i is never reread.
 */

    .text
    .globl  tri_left_apply
    .type   tri_left_apply, @function
    .align  16
tri_left_apply:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm14           /* scalar factor */

    movq    %rcx, %r8               /* r8 = dim                */
    movq    %r8, %r9
    shlq    $3, %r9                 /* r9 = dim*8 = col stride */

    testq   %rsi, %rsi
    jle     .Ldone
    testq   %r8, %r8
    jle     .Ldone

/* ===================== 4 columns of X at a time ===================== */
.Lcol4_loop:
    cmpq    $4, %rsi
    jl      .Lcol1_check

    movq    %rdx, %r10              /* L column pointer (i = 0) */
    xorq    %rbx, %rbx              /* i = 0 */
    leaq    (%rdi,%r9), %r12        /* column 1 */
    leaq    (%r12,%r9), %r13        /* column 2 */
    leaq    (%r13,%r9), %r14        /* column 3 */

    .align  16
.Li4_loop:
    movq    %r8, %r15
    subq    %rbx, %r15
    decq    %r15                    /* n = dim-1-i  (length of dot)   */
    leaq    8(,%rbx,8), %rbp        /* byte offset of element i+1     */

    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    addq    %rbp, %rcx              /* end offset of 4-wide part      */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    cmpq    %rcx, %rbp
    jae     .Lv4done

    .align  16
.Lv4:
    vmovupd (%r10,%rbp), %ymm4      /* L(i+1.., i) */
    vmovupd (%rdi,%rbp), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd (%r12,%rbp), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd (%r13,%rbp), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovupd (%r14,%rbp), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    $32, %rbp
    cmpq    %rcx, %rbp
    jb      .Lv4

.Lv4done:
    /* horizontal reductions */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    /* scalar remainder: offsets rbp .. dim*8 */
.Lt4:
    cmpq    %r9, %rbp
    jae     .Lt4done
    vmovsd  (%r10,%rbp), %xmm4
    vmovsd  (%rdi,%rbp), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r12,%rbp), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmovsd  (%r13,%rbp), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  (%r14,%rbp), %xmm8
    vmulsd  %xmm4, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm3, %xmm3
    addq    $8, %rbp
    jmp     .Lt4

.Lt4done:
    /* X(i,j) = factor * (X(i,j) + dot) for the four columns */
    leaq    (,%rbx,8), %rax
    vaddsd  (%rdi,%rax), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax)
    vaddsd  (%r12,%rax), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax)
    vaddsd  (%r13,%rax), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax)
    vaddsd  (%r14,%rax), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rax)

    addq    %r9, %r10               /* next column of L */
    incq    %rbx
    cmpq    %r8, %rbx
    jb      .Li4_loop

    leaq    (%r9,%r9), %rax
    addq    %rax, %rax              /* 4 * stride */
    addq    %rax, %rdi
    subq    $4, %rsi
    jmp     .Lcol4_loop

/* ===================== leftover columns, one at a time ===================== */
.Lcol1_check:
    testq   %rsi, %rsi
    jle     .Ldone

.Lcol1_loop:
    movq    %rdx, %r10
    xorq    %rbx, %rbx

    .align  16
.Li1_loop:
    movq    %r8, %r15
    subq    %rbx, %r15
    decq    %r15                    /* n = dim-1-i */
    leaq    8(,%rbx,8), %rbp

    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    addq    %rbp, %rcx

    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    %rcx, %rbp
    jae     .Lv1done

    .align  16
.Lv1:
    vmovupd (%r10,%rbp), %ymm4
    vmovupd (%rdi,%rbp), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $32, %rbp
    cmpq    %rcx, %rbp
    jb      .Lv1

.Lv1done:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

.Lt1:
    cmpq    %r9, %rbp
    jae     .Lt1done
    vmovsd  (%r10,%rbp), %xmm4
    vmovsd  (%rdi,%rbp), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %rbp
    jmp     .Lt1

.Lt1done:
    leaq    (,%rbx,8), %rax
    vaddsd  (%rdi,%rax), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax)

    addq    %r9, %r10
    incq    %rbx
    cmpq    %r8, %rbx
    jb      .Li1_loop

    addq    %r9, %rdi
    decq    %rsi
    jnz     .Lcol1_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   tri_left_apply, .-tri_left_apply
    .section .note.GNU-stack,"",@progbits
