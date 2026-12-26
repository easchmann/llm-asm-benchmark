# atax: y = A^T * (A * x)
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp)
#   A: m x n row-major, A[i*n + j]; x,y: n doubles; tmp: m doubles.
#
# GNU assembler, AT&T syntax, System V x86-64, AVX (VEX) only, no calls.

    .text
    .p2align 4
    .globl atax
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    mov    %rsi, %r15
    shl    $3, %r15            # r15 = 8*n (row stride in bytes)
    mov    %rdx, %rbx          # rbx = A (running row base pointer)
    mov    %r8,  %rbp          # rbp = y
    mov    %rcx, %r12          # r12 = x
    mov    %r9,  %r13          # r13 = tmp (running store pointer)

    # ------------------------------------------------------------------
    # Phase 0: y[j] = 0.0 for j in [0, n)
    # ------------------------------------------------------------------
    vxorpd %ymm4, %ymm4, %ymm4

    xor    %ecx, %ecx          # rcx = j
.Lzero_vec:
    lea    4(%rcx), %rax
    cmp    %rsi, %rax
    ja     .Lzero_tail
    vmovupd %ymm4, (%rbp,%rcx,8)
    add    $4, %rcx
    jmp    .Lzero_vec
.Lzero_tail:
    cmp    %rsi, %rcx
    jae    .Lzero_done
    vmovsd %xmm4, (%rbp,%rcx,8)
    inc    %rcx
    jmp    .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Phase 1: outer loop over rows i in [0, m)
    #   tmp[i] = sum_j A[i*n+j] * x[j]
    #   y[j]  += A[i*n+j] * tmp[i]
    # ------------------------------------------------------------------
    mov    %rdi, %r14          # r14 = m (outer loop counter)
.Louter:
    vxorpd %ymm0, %ymm0, %ymm0   # dot-product accumulator (4 partial sums)

    # --- inner loop A: vector dot product over floor(n/4) blocks ---
    xor    %ecx, %ecx          # rcx = j
.Ldot_vec:
    lea    4(%rcx), %rax
    cmp    %rsi, %rax
    ja     .Ldot_tail
    vmovupd (%rbx,%rcx,8), %ymm1     # A[i][j..j+3]
    vmovupd (%r12,%rcx,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $4, %rcx
    jmp    .Ldot_vec
.Ldot_tail:
    cmp    %rsi, %rcx
    jae    .Ldot_reduce
    vmovsd (%rbx,%rcx,8), %xmm1      # A[i][j]
    vmulsd (%r12,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    jmp    .Ldot_tail

.Ldot_reduce:
    # horizontal sum of the 4 lanes of ymm0 -> xmm0 lane 0
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = {p2, p3}
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = {p0+p2, p1+p3}
    vunpckhpd %xmm0, %xmm0, %xmm2    # xmm2 = {p1+p3, p1+p3}
    vaddsd %xmm2, %xmm0, %xmm0       # xmm0 = p0+p1+p2+p3

    vmovsd %xmm0, (%r13)             # store tmp[i]
    vbroadcastsd (%r13), %ymm3       # ymm3 = tmp[i] in all lanes
    add    $8, %r13                  # advance tmp pointer

    # --- inner loop B: y[j] += A[i][j] * tmp[i] over floor(n/4) blocks ---
    xor    %ecx, %ecx          # rcx = j
.Laxpy_vec:
    lea    4(%rcx), %rax
    cmp    %rsi, %rax
    ja     .Laxpy_tail
    vmovupd (%rbx,%rcx,8), %ymm1     # A[i][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm1      # * tmp[i]
    vmovupd (%rbp,%rcx,8), %ymm2     # old y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp,%rcx,8)
    add    $4, %rcx
    jmp    .Laxpy_vec
.Laxpy_tail:
    cmp    %rsi, %rcx
    jae    .Laxpy_done
    vmovsd (%rbx,%rcx,8), %xmm1      # A[i][j]
    vmulsd %xmm3, %xmm1, %xmm1       # * tmp[i] (low lane of ymm3)
    vaddsd (%rbp,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rcx,8)
    inc    %rcx
    jmp    .Laxpy_tail
.Laxpy_done:
    add    %r15, %rbx                # advance A to next row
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

    # Note: the vectorized dot product accumulates 4 partial sums and
    # reduces them at the end, so its result may differ from a strictly
    # sequential summation in the last ulp. All other operations follow
    # the reference order exactly.
