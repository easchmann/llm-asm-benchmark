.text
.globl lu
.type lu, @function
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              /* n */
    movq    %rdx, %r13              /* ipiv */
    movq    %rbx, %rbp
    shlq    $3, %rbp                /* row size in bytes */
    xorl    %r14d, %r14d            /* info */
    xorl    %r15d, %r15d            /* k */
                                    /* rsi points to row k */

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7             /* fabs mask */

.Louter_loop:
    leaq    (%rsi,%r15,8), %r8      /* &A[k*n+k] */
    movq    %r8, %rdi               /* &A[p*n+k] */
    movq    %r15, %r10              /* p = k */

    vmovsd  (%r8), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     /* best = fabs(A[k*n+k]) */

    leaq    1(%r15), %r9            /* i = k + 1 */
    cmpq    %rbx, %r9
    jge     .Lpivot_done
    leaq    (%r8,%rbp), %rcx

.Lpivot_loop:
    vmovsd  (%rcx), %xmm2
    vandpd  %xmm7, %xmm2, %xmm2     /* fabs(candidate) */
    vucomisd %xmm0, %xmm2
    jbe     .Lpivot_next            /* <= or unordered */

    vmovapd %xmm2, %xmm0
    movq    %r9, %r10
    movq    %rcx, %rdi

.Lpivot_next:
    addq    %rbp, %rcx
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lpivot_loop

.Lpivot_done:
    movq    %r10, (%r13,%r15,8)     /* ipiv[k] = p */

    vmovsd  (%rdi), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jp      .Lnonzero_pivot          /* NaN != 0.0 */
    jne     .Lnonzero_pivot

    testq   %r14, %r14
    jne     .Lupdate
    leaq    1(%r15), %r14           /* info = k + 1 */
    jmp     .Lupdate

.Lnonzero_pivot:
    cmpq    %r15, %r10
    je      .Ldivide_prepare

    /* Compute the base of row p from the saved pivot address. */
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rdi, %rcx
    subq    %rax, %rcx              /* row p base */

    xorl    %eax, %eax              /* byte offset */
    movq    %rbx, %r10              /* elements remaining */
    cmpq    $4, %r10
    jb      .Lswap_tail

.Lswap_vector:
    vmovupd (%rsi,%rax), %ymm0
    vmovupd (%rcx,%rax), %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    vmovupd %ymm0, (%rcx,%rax)
    addq    $32, %rax
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lswap_vector

.Lswap_tail:
    testq   %r10, %r10
    jz      .Ldivide_prepare

.Lswap_scalar:
    vmovsd  (%rsi,%rax), %xmm0
    vmovsd  (%rcx,%rax), %xmm1
    vmovsd  %xmm1, (%rsi,%rax)
    vmovsd  %xmm0, (%rcx,%rax)
    addq    $8, %rax
    decq    %r10
    jnz     .Lswap_scalar

.Ldivide_prepare:
    vmovsd  (%r8), %xmm2            /* A[k*n+k] */
    leaq    1(%r15), %r9
    cmpq    %rbx, %r9
    jge     .Lupdate
    leaq    (%r8,%rbp), %rcx

.Ldivide_loop:
    vmovsd  (%rcx), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    %rbp, %rcx
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Ldivide_loop

.Lupdate:
    leaq    1(%r15), %r9            /* first trailing row/column */
    movq    %rbx, %r8
    subq    %r9, %r8                /* trailing dimension */
    jle     .Louter_next

    leaq    (%rsi,%rbp), %rcx       /* base of row i */
    leaq    8(%rsi,%r15,8), %r11    /* &A[k*n+k+1] */

.Lupdate_row:
    vbroadcastsd (%rcx,%r15,8), %ymm3  /* A[i*n+k] */
    leaq    8(%rcx,%r15,8), %rdi    /* &A[i*n+k+1] */
    movq    %r11, %rdx
    movq    %r8, %r10

    cmpq    $4, %r10
    jb      .Lupdate_tail

.Lupdate_vector:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rdx
    addq    $32, %rdi
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lupdate_vector

.Lupdate_tail:
    testq   %r10, %r10
    jz      .Lupdate_row_done

.Lupdate_scalar:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%rdi), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %r10
    jnz     .Lupdate_scalar

.Lupdate_row_done:
    addq    %rbp, %rcx
    incq    %r9
    cmpq    %rbx, %r9
    jl      .Lupdate_row

.Louter_next:
    incq    %r15
    addq    %rbp, %rsi
    cmpq    %rbx, %r15
    jl      .Louter_loop

    movq    %r14, %rax
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
.section .note.GNU-stack,"",@progbits
