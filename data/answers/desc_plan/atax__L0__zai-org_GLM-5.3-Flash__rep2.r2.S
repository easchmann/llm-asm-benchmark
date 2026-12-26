# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# Computes:
#   y = 0
#   for i in [0,m):
#       tmp[i] = sum_j A[i*n+j] * x[j]
#       y[j]  += A[i*n+j] * tmp[i]   (fused into the same row pass)
#
# GNU assembler, AT&T syntax, System V AMD64, AVX+FMA (no AVX-512).

    .text
    .globl atax
    .type  atax, @function
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Argument registers (System V):
    #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    mov    %rdx, %rbx                 # rbx = A base (never changes)
    mov    %rcx, %r12                 # r12 = x base (never changes)
    mov    %r8,  %r13                 # r13 = y base (never changes)
    mov    %r9,  %r14                 # r14 = tmp running pointer (+8 per row)
    mov    %rsi, %r15
    shl    $3,   %r15                 # r15 = row stride in bytes = n*8
    mov    %r15, %rsi
    and    $-32, %rsi                 # rsi = (n & ~3)*8  (vector limit)
                                      # rdi = m (row counter, used in place)

    vpxor  %ymm15, %ymm15, %ymm15     # ymm15 = all zeros

    # ------------------------------------------------------------------
    # Phase 0: zero y[0..n)
    # ------------------------------------------------------------------
    xor    %eax, %eax
.Lzero_vec:
    cmp    %rsi, %rax
    jae    .Lzero_tail
    vmovupd %ymm15, (%r13,%rax)
    add    $32, %rax
    jmp    .Lzero_vec
.Lzero_tail:
    cmp    %r15, %rax
    jae    .Lzero_done
    vmovsd %xmm15, (%r13,%rax)
    add    $8, %rax
    jmp    .Lzero_tail
.Lzero_done:

    # rbp = current A row pointer
    mov    %rbx, %rbp

    # ------------------------------------------------------------------
    # Main row loop (i = 0 .. m-1)
    # ------------------------------------------------------------------
.Lrow_loop:
    # ---- Phase 1: tmp[i] = dot(A_row, x) ------------------------------
    vpxor  %ymm1, %ymm1, %ymm1        # ymm1 = dot accumulator
    xor    %eax, %eax
.Ldot_vec:
    cmp    %rsi, %rax
    jae    .Ldot_tail
    vmovupd (%rbp,%rax), %ymm0        # A[i*n + j .. j+3]
    vmovupd (%r12,%rax), %ymm3        # x[j .. j+3]
    vfmadd231pd %ymm3, %ymm0, %ymm1   # acc += A*x
    add    $32, %rax
    jmp    .Ldot_vec
.Ldot_tail:
    vpxor  %xmm4, %xmm4, %xmm4        # scalar tail accumulator
.Ldot_scalar:
    cmp    %r15, %rax
    jae    .Ldot_reduce
    vmovsd (%rbp,%rax), %xmm0
    vmovsd (%r12,%rax), %xmm3
    vfmadd231sd %xmm3, %xmm0, %xmm4   # xmm4 += a * x
    add    $8, %rax
    jmp    .Ldot_scalar
.Ldot_reduce:
    # horizontal sum of the four lanes of ymm1, plus scalar-tail sum.
    # ymm1 lanes: [d0, d1, d2, d3]
    vextractf128 $1, %ymm1, %xmm0     # xmm0 = [d2, d3]
    addpd  %xmm1, %xmm0               # xmm0 = [d0+d2, d1+d3]
    vshufpd $1, %xmm0, %xmm0, %xmm1   # xmm1 = [_, d1+d3] (low lane = d1+d3)
    addsd  %xmm1, %xmm0               # xmm0 low = d0+d1+d2+d3
    addsd  %xmm4, %xmm0               # add scalar-tail part
    vmovsd %xmm0, (%r14)              # tmp[i] = result

    # ---- Phase 2: y[j] += A[i*n+j] * tmp[i] (this row) ------------------
    vbroadcastsd (%r14), %ymm2        # ymm2 = t in all lanes (low lane = t)
    xor    %eax, %eax
.Ly_vec:
    cmp    %rsi, %rax
    jae    .Ly_tail
    vmovupd (%rbp,%rax), %ymm3        # A row
    vmovupd (%r13,%rax), %ymm4        # y
    vfmadd231pd %ymm2, %ymm3, %ymm4   # y = A*t + y
    vmovupd %ymm4, (%r13,%rax)
    add    $32, %rax
    jmp    .Ly_vec
.Ly_tail:
    cmp    %r15, %rax
    jae    .Ly_rowend
    vmovsd (%rbp,%rax), %xmm3
    vmovsd (%r13,%rax), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4   # xmm4 += a * t  (xmm2 low lane = t)
    vmovsd %xmm4, (%r13,%rax)
    add    $8, %rax
    jmp    .Ly_tail

.Ly_rowend:
    add    %r15, %rbp                 # advance to next row of A
    add    $8,   %r14                 # advance tmp pointer
    dec    %rdi
    jnz    .Lrow_loop

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
.Lfunc_end:
    .size atax, .Lfunc_end-atax
