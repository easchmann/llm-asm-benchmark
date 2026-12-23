# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   B <- alpha * A^T * B
#
# A : m x m unit lower triangular, row-major; only the strictly lower part
#     (element (k,i) with k > i) is used.  A^T is unit *upper* triangular,
#     so row i of A^T is column i of A:
#         (A^T)(i,k) = A(k,i), nonzero for k >= i (diagonal entry = 1).
#
# Hence for each row i of B (indices 0..m-1):
#     B(i,:) <- alpha * ( B(i,:) + sum_{k=i+1..m-1} A(k,i) * B(k,:) )
#
# Rows are updated in ASCENDING order: when row i is computed, rows k > i
# still hold the original input values, so the operation is exact in place.
#
# AT&T syntax, System V AMD64:  rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B
# Vector width: one AVX ymm (4 doubles), 2-way unrolled inner k loop.
# Uses only SSE2/AVX/AVX2 (no FMA3, no AVX-512).
# ---------------------------------------------------------------------------
    .text
    .globl trmm
    .type  trmm, @function

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13

    /* keep alpha in three widths */
    vmovapd      %xmm0, %xmm13            # xmm13 = alpha (scalar)
    vunpcklpd    %xmm13, %xmm13, %xmm14   # xmm14 = [alpha, alpha]
    vbroadcastsd %xmm13, %ymm15           # ymm15 = alpha x 4

    movq %rsi, %r12
    shlq $3, %r12                         # r12 = n * 8  (B row stride in bytes)
    movq %rdi, %r13
    shlq $3, %r13                         # r13 = m * 8  (A row stride in bytes)

    xorl %r8d, %r8d                       # r8 = i, current row index

.Liloop:
    # r9 = &B[i][0] = B + i*n*8
    movq %r8, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r9

    xorl %ebx, %ebx                       # rbx = byte offset within the row

    # ------------------------- chunk of 8 doubles -------------------------
.Lc8:
    movq %r12, %rax
    subq %rbx, %rax
    cmpq $64, %rax
    jb .Lc4

    vmovupd (%r9,%rbx),   %ymm0           # acc0 = B(i, j..j+3)
    vmovupd 32(%r9,%rbx), %ymm1           # acc1 = B(i, j+4..j+7)

    # r10 = &A(i+1, i) = A + (i*m + i + m)*8
    movq %r8, %rax
    imulq %r13, %rax                      # i * m * 8
    leaq (%rdx,%rax,1), %r10              # &A(i, 0)
    leaq (%r10,%r8,8), %r10               # &A(i, i)
    addq %r13, %r10                       # &A(i+1, i)
    leaq (%r9,%r12), %r11                 # r11 = B + (i+1)*n*8
    addq %rbx, %r11                       # r11 = &B(i+1, j)
    movq %rdi, %rax
    subq %r8, %rax
    decq %rax                             # rax = m - i - 1 (k loop count)
    testq %rax, %rax
    jz .Lst8
    .p2align 4
.Lk8:
    vbroadcastsd (%r10), %ymm2            # c = A(k, i)
    vmulpd  (%r11),      %ymm2, %ymm3     # c * B(k, j..j+3)
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%r11),    %ymm2, %ymm3     # c * B(k, j+4..j+7)
    vaddpd  %ymm3, %ymm1, %ymm1
    addq %r13, %r10                       # advance to A(k+1, i)
    addq %r12, %r11                       # advance to row k+1 of B
    decq %rax
    jnz .Lk8
.Lst8:
    vmulpd %ymm15, %ymm0, %ymm0           # * alpha
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%r9,%rbx)
    vmovupd %ymm1, 32(%r9,%rbx)
    addq $64, %rbx
    jmp .Lc8

    # ------------------------- chunk of 4 doubles -------------------------
.Lc4:
    movq %r12, %rax
    subq %rbx, %rax
    cmpq $32, %rax
    jb .Lc2

    vmovupd (%r9,%rbx),   %ymm0

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,1), %r10
    leaq (%r10,%r8,8), %r10
    addq %r13, %r10
    leaq (%r9,%r12), %r11
    addq %rbx, %r11
    movq %rdi, %rax
    subq %r8, %rax
    decq %rax
    testq %rax, %rax
    jz .Lst4
    .p2align 4
.Lk4:
    vbroadcastsd (%r10), %ymm2
    vmulpd  (%r11),     %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq %r13, %r10
    addq %r12, %r11
    decq %rax
    jnz .Lk4
.Lst4:
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rbx)
    addq $32, %rbx
    jmp .Lc4

    # ------------------------- chunk of 2 doubles -------------------------
.Lc2:
    movq %r12, %rax
    subq %rbx, %rax
    cmpq $16, %rax
    jb .Lc1

    vmovupd (%r9,%rbx),   %xmm0

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,1), %r10
    leaq (%r10,%r8,8), %r10
    addq %r13, %r10
    leaq (%r9,%r12), %r11
    addq %rbx, %r11
    movq %rdi, %rax
    subq %r8, %rax
    decq %rax
    testq %rax, %rax
    jz .Lst2
.Lk2:
    vmovsd     (%r10), %xmm2              # c = A(k, i)
    vunpcklpd  %xmm2, %xmm2, %xmm2       # c in both lanes
    vmulpd     (%r11), %xmm2, %xmm3      # c * B(k, j..j+1)
    vaddpd     %xmm3, %xmm0, %xmm0
    addq %r13, %r10
    addq %r12, %r11
    decq %rax
    jnz .Lk2
.Lst2:
    vmulpd %xmm14, %xmm0, %xmm0
    vmovupd %xmm0, (%r9,%rbx)
    addq $16, %rbx
    jmp .Lc2

    # ------------------------- single element ------------------------------
.Lc1:
    cmpq %r12, %rbx
    jae .Lnexti                           # whole row done

    vmovsd (%r9,%rbx),    %xmm0

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,1), %r10
    leaq (%r10,%r8,8), %r10
    addq %r13, %r10
    leaq (%r9,%r12), %r11
    addq %rbx, %r11
    movq %rdi, %rax
    subq %r8, %rax
    decq %rax
    testq %rax, %rax
    jz .Lst1
.Lk1:
    vmovsd  (%r10), %xmm1                 # c = A(k, i)
    vmulsd  (%r11), %xmm1, %xmm2          # c * B(k, j)
    vaddsd  %xmm2, %xmm0, %xmm0
    addq %r13, %r10
    addq %r12, %r11
    decq %rax
    jnz .Lk1
.Lst1:
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rbx)
    addq $8, %rbx
    jmp .Lc1

.Lnexti:
    incq %r8
    cmpq %r8, %rdi                        # i < m ?
    jg .Liloop

    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
