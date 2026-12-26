# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B, where A is an m x m unit lower triangular
# matrix (only strictly lower entries used; diagonal is implicitly 1) and
# B is an m x n matrix overwritten in place.  Row-major layout.
#
# Since A^T(i,k) = A(k,i) is nonzero only for k >= i (with A(i,i) = 1):
#
#     B(i,:) = alpha * ( B(i,:) + sum_{k=i+1}^{m-1} A(k,i) * B(k,:) )
#
# Rows are processed top to bottom; row i reads rows k > i, which are still
# their original values at that point, so in-place update is safe.
#
# The j (column) dimension is vectorized 4 doubles at a time with AVX
# (256-bit), with a scalar tail for the remaining (n mod 4) columns.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r13
    push    %r14
    push    %r15

    # ymm10 = alpha broadcast to all four lanes
    vbroadcastsd %xmm0, %ymm10

    movq    %rdi, %r9
    shlq    $3, %r9                 # r9  = m * 8  (row stride of A in bytes)
    movq    %rsi, %r8
    shlq    $3, %r8                 # r8  = n * 8  (row stride of B in bytes)
    movq    %r8, %r10
    andq    $-32, %r10              # r10 = bytes covered by full 32-byte blocks

    xorl    %ebx, %ebx              # i = 0

.L_row:
    # r15 = B + i * n8  -> start of row i of B
    movq    %rbx, %r15
    imulq   %r8, %r15
    addq    %rcx, %r15

    xorl    %ebp, %ebp              # rbp = j byte offset within the row

.L_jvec:
    cmpq    %r10, %rbp
    jae     .L_jtail

    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0

    # r13 = A + (i+1)*m8 + i*8   -> element A(i+1, i)
    movq    %rbx, %r13
    imulq   %r9, %r13
    leaq    (%r13,%rbx,8), %r13
    addq    %r9, %r13
    addq    %rdx, %r13

    # r14 = B + (i+1)*n8 + j    -> element B(i+1, j)
    leaq    (%r15,%r8), %r14
    addq    %rbp, %r14

    movq    %rdi, %rax
    subq    %rbx, %rax
    decq    %rax                    # count = m - i - 1
    jz      .L_vstore
.L_kvec:
    vbroadcastsd (%r13), %ymm11     # broadcast A(k, i)
    vmulpd  (%r14), %ymm11, %ymm2   # A(k,i) * B(k, j..j+3)
    vaddpd  %ymm2, %ymm0, %ymm0     # acc += ...
    addq    %r9, %r13               # next row of A (same column i)
    addq    %r8, %r14               # next row of B (same columns)
    decq    %rax
    jnz     .L_kvec

.L_vstore:
    vmulpd  %ymm10, %ymm0, %ymm0    # acc * alpha
    vmovupd (%r15,%rbp), %ymm1      # b = B(i, j..j+3)
    vmulpd  %ymm10, %ymm1, %ymm1    # b * alpha
    vaddpd  %ymm1, %ymm0, %ymm0     # alpha * (b + acc)
    vmovupd %ymm0, (%r15,%rbp)
    addq    $32, %rbp
    jmp     .L_jvec

.L_jtail:
    # scalar tail: columns from rbp up to n*8 (handles n mod 4 columns)
    cmpq    %r8, %rbp
    jae     .L_nextrow

    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0

    movq    %rbx, %r13
    imulq   %r9, %r13
    leaq    (%r13,%rbx,8), %r13
    addq    %r9, %r13
    addq    %rdx, %r13              # r13 = &A(i+1, i)

    leaq    (%r15,%r8), %r14
    addq    %rbp, %r14              # r14 = &B(i+1, j)

    movq    %rdi, %rax
    subq    %rbx, %rax
    decq    %rax                    # count = m - i - 1
    jz      .L_tstore
.L_ktail:
    vmovsd  (%r13), %xmm1
    vmulsd  (%r14), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r9, %r13
    addq    %r8, %r14
    decq    %rax
    jnz     .L_ktail

.L_tstore:
    vmulsd  %xmm10, %xmm0, %xmm0    # acc * alpha (low lane of ymm10 = alpha)
    vmovsd  (%r15,%rbp), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rbp)
    addq    $8, %rbp
    jmp     .L_jtail

.L_nextrow:
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L_row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    pop     %rbp
    ret

    .size   trmm, .-trmm
