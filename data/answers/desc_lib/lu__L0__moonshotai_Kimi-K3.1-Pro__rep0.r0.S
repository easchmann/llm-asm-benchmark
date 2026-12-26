.text
.globl lu
.type lu, @function

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = n */
    movq    %rsi, %r13              /* r13 = A */
    movq    %rdx, %r14              /* r14 = ipiv */
    xorl    %r15d, %r15d            /* r15 = info */
    xorl    %ebx, %ebx              /* rbx = k */

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7             /* low-double absolute-value mask */
    vxorpd  %xmm6, %xmm6, %xmm6     /* 0.0 */

.Louter_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    /*
     * Select the pivot.  rsi initially addresses A[k*n+k], then walks
     * down column k.  xmm1 holds fabs(A[p*n+k]).
     */
    movq    %rbx, %rbp              /* p = k */
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %rsi

    vmovsd  (%rsi), %xmm0
    vandpd  %xmm7, %xmm0, %xmm1

    leaq    1(%rbx), %r8            /* i = k + 1 */
    cmpq    %r12, %r8
    jge     .Lpivot_done

    movq    %r12, %r9
    shlq    $3, %r9                 /* row stride in bytes */
    addq    %r9, %rsi

.Lpivot_loop:
    vmovsd  (%rsi), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0

    /* Unordered compares must not select a new pivot. */
    vucomisd %xmm1, %xmm0
    jbe     .Lno_pivot_update

    movq    %r8, %rbp
    vmovapd %xmm0, %xmm1

.Lno_pivot_update:
    incq    %r8
    addq    %r9, %rsi
    cmpq    %r12, %r8
    jl      .Lpivot_loop

.Lpivot_done:
    movq    %rbp, (%r14,%rbx,8)     /* ipiv[k] = p */

    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    vmovsd  (%r13,%rax,8), %xmm2    /* A[p*n+k], also the divisor */

    /* Both NaNs and nonzero numbers take the nonzero branch. */
    vucomisd %xmm6, %xmm2
    jp      .Lnonzero_pivot
    jne     .Lnonzero_pivot

    testq   %r15, %r15
    jne     .Lafter_division
    leaq    1(%rbx), %r15           /* info = k + 1 */
    jmp     .Lafter_division

.Lnonzero_pivot:
    cmpq    %rbx, %rbp
    je      .Lafter_swap

    /* Swap complete rows k and p. */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi

    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi

    movq    %r12, %rdx
    cmpq    $4, %rdx
    jb      .Lswap_tail_test

.Lswap_vector_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lswap_vector_loop

.Lswap_tail_test:
    testq   %rdx, %rdx
    jz      .Lafter_swap

.Lswap_scalar_loop:
    movq    (%rsi), %rax
    movq    (%rdi), %rcx
    movq    %rcx, (%rsi)
    movq    %rax, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jne     .Lswap_scalar_loop

.Lafter_swap:
    /* Divide every entry below the pivot by the divisor in xmm2. */
    leaq    1(%rbx), %r8
    cmpq    %r12, %r8
    jge     .Lafter_division

    movq    %r12, %r9
    subq    %r8, %r9                /* number of rows to divide */

    movq    %r12, %r10
    shlq    $3, %r10                /* row stride */

    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi     /* row k+1 */

    movq    %rbx, %rcx
    shlq    $3, %rcx                /* byte offset of column k */

.Ldivision_loop:
    vmovsd  (%rdi,%rcx), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    %r10, %rdi
    decq    %r9
    jne     .Ldivision_loop

.Lafter_division:
    /*
     * Trailing update:
     *   A[i,j] -= A[i,k] * A[k,j],  i,j > k.
     *
     * r8  = number of rows remaining
     * r10 = number of columns to update in each row
     * rsi = base of row k
     * rdi = base of row i, initially row k+1
     */
    leaq    1(%rbx), %rax
    cmpq    %r12, %rax
    jge     .Louter_next

    movq    %r12, %r8
    subq    %rax, %r8
    movq    %r12, %r10
    subq    %rax, %r10

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi

    movq    %r12, %r9
    shlq    $3, %r9
    leaq    (%rsi,%r9), %rdi

    movq    %rbx, %rbp
    shlq    $3, %rbp                /* byte offset of A[i,k] */

    leaq    1(%rbx), %r11
    shlq    $3, %r11                /* byte offset of column k+1 */

.Lupdate_row_loop:
    vbroadcastsd (%rdi,%rbp), %ymm3 /* A[i,k] in every lane */

    movq    %r10, %rax
    leaq    (%rdi,%r11), %rcx       /* &A[i,k+1] */
    leaq    (%rsi,%r11), %rdx       /* &A[k,k+1] */

    cmpq    $4, %rax
    jb      .Lupdate_tail_test

.Lupdate_vector_loop:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%rcx), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lupdate_vector_loop

.Lupdate_tail_test:
    testq   %rax, %rax
    jz      .Lupdate_row_done

.Lupdate_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%rcx), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    addq    $8, %rcx
    addq    $8, %rdx
    decq    %rax
    jne     .Lupdate_scalar_loop

.Lupdate_row_done:
    addq    %r9, %rdi
    decq    %r8
    jne     .Lupdate_row_loop

.Louter_next:
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    movq    %r15, %rax
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
.section .note.GNU-stack,"",@progbits
