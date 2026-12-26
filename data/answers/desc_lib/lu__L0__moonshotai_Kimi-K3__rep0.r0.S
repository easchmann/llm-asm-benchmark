/* lu.S
 *
 * long lu(long n, double *A, long *ipiv)
 *   %rdi = n, %rsi = A (row-major n x n matrix), %rdx = ipiv (n longs)
 * Returns info in %rax.
 *
 * LU factorization with partial pivoting, exactly as the reference C code.
 * AT&T syntax, System V AMD64 ABI.  SSE2/AVX/AVX2 only, no external calls.
 *
 * Registers reserved across the outer (k) loop:
 *   %rbx   k
 *   %rbp   info
 *   %r12   byte address of row k base       = A + 8*k*n
 *   %r13   row stride in bytes              = 8*n
 *   %xmm7  low qword = 0x7fffffffffffffff   (fabs mask)
 */

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm7

    xorl    %ebp, %ebp              # info = 0
    xorl    %ebx, %ebx              # k = 0
    movq    %rsi, %r12              # row base for k = 0
    leaq    (,%rdi,8), %r13         # stride = 8*n bytes

.Lk_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

    leaq    (%r12,%rbx,8), %r8      # %r8 = &A[k][k] for this whole iteration

    /* ---- pivot search: p = argmax of |A[i][k]| over i >= k ---- */
    vmovsd  (%r8), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     # best = |A[k][k]|
    movq    %rbx, %rcx              # p = k
    leaq    (%r8,%r13), %rax        # scan pointer &A[k+1][k]
    leaq    1(%rbx), %r9            # i = k + 1
.Lpivot_scan:
    cmpq    %rdi, %r9
    jge     .Lpivot_done
    vmovsd  (%rax), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     # |A[i][k]|
    vucomisd %xmm1, %xmm0           # compare candidate vs best
    jbe     .Lpivot_next            # not strictly greater (also handles NaN)
    vmovapd %xmm0, %xmm1
    movq    %r9, %rcx
.Lpivot_next:
    addq    %r13, %rax
    incq    %r9
    jmp     .Lpivot_scan
.Lpivot_done:
    movq    %rcx, (%rdx,%rbx,8)     # ipiv[k] = p

    /* load A[p][k] = *(r8 + (p-k)*stride) */
    movq    %rcx, %rax
    subq    %rbx, %rax
    imulq   %r13, %rax
    vmovsd  (%r8,%rax), %xmm0

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lpivot_nonzero         # NaN counts as nonzero (as in C)
    jne     .Lpivot_nonzero

    /* zero pivot: record info only the first time */
    testq   %rbp, %rbp
    jne     .Lupdate
    leaq    1(%rbx), %rbp           # info = k + 1
    jmp     .Lupdate

.Lpivot_nonzero:
    /* swap rows k and p, all n columns, if they differ */
    cmpq    %rbx, %rcx
    je      .Lscale
    leaq    (%r12,%rax), %r14       # row p base = row k base + (p-k)*stride
    xorq    %r9, %r9                # byte offset within the rows
    movq    %rdi, %r10              # columns remaining
.Lswap_vec:
    cmpq    $4, %r10
    jl      .Lswap_scalar
    vmovupd (%r12,%r9), %ymm0
    vmovupd (%r14,%r9), %ymm1
    vmovupd %ymm1, (%r12,%r9)
    vmovupd %ymm0, (%r14,%r9)
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Lswap_vec
.Lswap_scalar:
    testq   %r10, %r10
    je      .Lscale
.Lswap_scalar_loop:
    vmovsd  (%r12,%r9), %xmm0
    vmovsd  (%r14,%r9), %xmm1
    vmovsd  %xmm1, (%r12,%r9)
    vmovsd  %xmm0, (%r14,%r9)
    addq    $8, %r9
    decq    %r10
    jne     .Lswap_scalar_loop

.Lscale:
    /* A[i][k] /= A[k][k] for i = k+1 .. n-1 (pivot is at [k][k] after swap) */
    leaq    1(%rbx), %r9
    cmpq    %rdi, %r9
    jge     .Lupdate
    vmovsd  (%r8), %xmm3            # pivot value
    leaq    (%r8,%r13), %rax        # &A[k+1][k]
.Lscale_loop:
    vmovsd  (%rax), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    %r13, %rax
    incq    %r9
    cmpq    %r9, %rdi
    jg      .Lscale_loop

.Lupdate:
    /* trailing update: A[i][j] -= A[i][k]*A[k][j] for i,j = k+1 .. n-1 */
    leaq    1(%rbx), %r9
    cmpq    %rdi, %r9
    jge     .Lnext_k                # no trailing block

    movq    %rdi, %rax
    subq    %rbx, %rax
    decq    %rax                    # m = n-k-1 = width of trailing block (>= 1)
    leaq    8(%r8), %r11            # prow_k = &A[k][k+1]   (fixed over i)
    leaq    (%r8,%r13), %rcx        # pcol   = &A[k+1][k]
    leaq    8(%r8,%r13), %r10       # prow_i = &A[k+1][k+1]
.Lupdate_i:
    vbroadcastsd (%rcx), %ymm0      # A[i][k]
    movq    %r11, %r14              # walk over A[k][j]
    movq    %r10, %r15              # walk over A[i][j]
    movq    %rax, %r8               # columns left in this row
.Lupdate_vec:
    cmpq    $4, %r8
    jl      .Lupdate_scalar
    vmulpd  (%r14), %ymm0, %ymm1
    vmovupd (%r15), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %r8
    jmp     .Lupdate_vec
.Lupdate_scalar:
    testq   %r8, %r8
    je      .Lupdate_row_done
.Lupdate_scalar_loop:
    vmulsd  (%r14), %xmm0, %xmm1    # low lane of xmm0 = broadcast A[i][k]
    vmovsd  (%r15), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)
    addq    $8, %r14
    addq    $8, %r15
    decq    %r8
    jne     .Lupdate_scalar_loop
.Lupdate_row_done:
    addq    %r13, %rcx              # next i: advance &A[i][k] and &A[i][k+1]
    addq    %r13, %r10
    incq    %r9
    cmpq    %r9, %rdi
    jg      .Lupdate_i

.Lnext_k:
    addq    %r13, %r12              # next row base
    incq    %rbx
    jmp     .Lk_loop

.Ldone:
    movq    %rbp, %rax              # return info
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
