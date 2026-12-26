# atax: y = A^T * (A * x)
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp)
#   A: m x n row-major (element (i,j) = A[i*n+j]); x,y: n doubles;
#   tmp: m doubles (scratch).
#
# GNU assembler, AT&T syntax, System V x86-64. AVX (VEX-encoded) only.
# Leaf function: no calls, no stack frame, no alignment assumptions.
#
# tmp[i] = sum_j A[i*n+j] * x[j]      (vectorized dot, 4 partial sums,
#                                       reduced at the end)
# y[j]  += A[i*n+j] * tmp[i]          (vectorized axpy, reference order)

    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Arguments: rdi=m  rsi=n  rdx=A  rcx=x  r8=y  r9=tmp
    mov    %rsi, %r15
    shl    $3, %r15             # r15 = 8*n  (A row stride in bytes)
    mov    %rdx, %rbx           # rbx = A (running row base pointer)
    mov    %r8,  %rbp           # rbp = y
    mov    %rcx, %r12           # r12 = x
    mov    %r9,  %r13           # r13 = tmp (running write pointer)
    mov    %rdi, %r14           # r14 = m (outer loop counter, counts down)

    # ------------------------------------------------------------------
    # Phase 0: y[j] = 0.0 for j in [0, n)
    # Vector part covers j in [0, n & ~3); scalar tail covers the rest.
    # ------------------------------------------------------------------
    vxorpd %ymm4, %ymm4, %ymm4      # zero vector (its low lane zeros scalars)
    mov    %rsi, %rdx
    and    $-4, %rdx                # rdx = n & ~3 (elements in vector part)
    xor    %ecx, %ecx               # rcx = j (element index)
.Lzero_vec:
    cmp    %rdx, %rcx
    jae    .Lzero_tail
    vmovupd %ymm4, (%rbp,%rcx,8)    # y[j..j+3] = 0.0
    add    $4, %rcx
    jmp    .Lzero_vec
.Lzero_tail:
    cmp    %rsi, %rcx
    jae    .Lzero_done
    vmovsd %xmm4, (%rbp,%rcx,8)     # y[j] = 0.0
    inc    %rcx
    jmp    .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Phase 1: for each row i of A:
    #   tmp[i] = sum_j A[i*n+j] * x[j]
    #   y[j]  += A[i*n+j] * tmp[i]
    # ------------------------------------------------------------------
.Louter:
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = 4 partial sums, zeroed per row

    # --- inner loop A: vector dot product, j in [0, n & ~3) step 4 ---
    mov    %rsi, %rdx
    and    $-4, %rdx                # rdx = n & ~3
    xor    %ecx, %ecx               # rcx = j
.Ldot_vec:
    cmp    %rdx, %rcx
    jae    .Ldot_tail
    vmovupd (%rbx,%rcx,8), %ymm1    # A[i][j..j+3]
    vmovupd (%r12,%rcx,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # A block * x block
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate (commutative adds)
    add    $4, %rcx
    jmp    .Ldot_vec
.Ldot_tail:
    cmp    %rsi, %rcx
    jae    .Ldot_reduce
    vmovsd (%rbx,%rcx,8), %xmm1     # A[i][j]
    vmulsd (%r12,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    jmp    .Ldot_tail

.Ldot_reduce:
    # horizontal sum of the 4 lanes of ymm0 into xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {p2, p3}
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = {p0+p2(+tail), p1+p3}
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = {p1+p3, p0+p2}
    vaddsd %xmm1, %xmm0, %xmm0      # lane0 = p0+p1+p2+p3

    vmovsd %xmm0, (%r13)            # store tmp[i]
    vmovddup %xmm0, %xmm3           # xmm3 = {t, t}   (VEX op clears ymm3 high)
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = {t, t, t, t}
    add    $8, %r13                 # advance tmp pointer

    # --- inner loop B: y[j] += A[i][j] * t, j in [0, n & ~3) step 4 ---
    mov    %rsi, %rdx
    and    $-4, %rdx                # rdx = n & ~3
    xor    %ecx, %ecx               # rcx = j
.Laxpy_vec:
    cmp    %rdx, %rcx
    jae    .Laxpy_tail
    vmovupd (%rbx,%rcx,8), %ymm1    # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1     # * t
    vmovupd (%rbp,%rcx,8), %ymm2    # old y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1     # + old y
    vmovupd %ymm1, (%rbp,%rcx,8)    # store back
    add    $4, %rcx
    jmp    .Laxpy_vec
.Laxpy_tail:
    cmp    %rsi, %rcx
    jae    .Laxpy_done
    vmovsd (%rbx,%rcx,8), %xmm1     # A[i][j]
    vmulsd %xmm3, %xmm1, %xmm1      # * t (low lane of ymm3)
    vaddsd (%rbp,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rcx,8)
    inc    %rcx
    jmp    .Laxpy_tail
.Laxpy_done:
    add    %r15, %rbx               # advance A to the next row
    dec    %r14
    jne    .Louter

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size atax, .-atax
