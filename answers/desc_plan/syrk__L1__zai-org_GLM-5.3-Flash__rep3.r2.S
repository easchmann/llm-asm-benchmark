# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# For every row i of C and every column j <= i:
#     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
# Entries of C above the diagonal are left untouched.
#
# System V AMD64 argument registers (integer and FP classes are assigned
# independently, so the pointers land in rdx/rcx and the doubles in xmm0/xmm1):
#     n -> %rdi, m -> %rsi, alpha -> %xmm0, beta -> %xmm1, C -> %rdx, A -> %rcx
#
# GNU assembler, AT&T syntax.  Leaf function (no calls).  Vector code is
# AVX (VEX-encoded), 4 doubles per YMM register.
#
# NOTE ON THE PREVIOUS BUG: the beta-scaling pass multiplied a 2-lane
# register by %xmm1 (beta).  The System V ABI only guarantees beta in the
# LOW 64 bits of %xmm1; the high lane is unspecified, so every second
# (odd-column) element of each row was scaled by garbage.  The fix is to
# broadcast beta (and alpha) into all lanes once at entry.

    .text
    .globl syrk
    .type  syrk, @function
    .p2align 4
syrk:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp                  # stack slots at exit-of-entry:
                                      #   0(%rsp) = mv = m/4  (4-wide k iterations)
                                      #   8(%rsp) = mr = m&3  (scalar k tail count)
                                      #  16(%rsp) = alpha copy (for vbroadcastsd)
                                      #  24(%rsp) = beta  copy (for vbroadcastsd)

    # ---- derive constants ------------------------------------------------
    mov    %rsi, %rax
    shr    $2, %rax
    mov    %rax, (%rsp)               # mv = m / 4
    mov    %rsi, %rax
    and    $3, %rax
    mov    %rax, 8(%rsp)              # mr = m & 3
    mov    %rsi, %rax
    shl    $3, %rax
    mov    %rax, %r13                 # %r13 = A row stride in bytes = m*8
    mov    %rdi, %rax
    shl    $3, %rax
    mov    %rax, %r14                 # %r14 = C row stride in bytes = n*8
    mov    %rdi, %r15                 # %r15 = n (outer loop limit)
    mov    %rdx, %rbx                 # %rbx = C base
    mov    %rcx, %r12                 # %r12 = A base

    # ---- broadcast alpha and beta into all lanes --------------------------
    movsd  %xmm0, 16(%rsp)
    movsd  %xmm1, 24(%rsp)
    vbroadcastsd 16(%rsp), %ymm15    # ymm15 = alpha[4]
    vbroadcastsd 24(%rsp), %ymm14    # ymm14 = beta[4]

    xor    %ebp, %ebp                 # i = 0

.Louter:
    # ---- per-row setup ---------------------------------------------------
    mov    %rbp, %rax
    imul   %r14, %rax                 # i * (n*8)
    mov    %rbp, %rdx
    imul   %r13, %rdx                 # i * (m*8)
    lea    (%rbx,%rax), %r9           # %r9  = &C[i][0]
    lea    (%r12,%rdx), %r8           # %r8  = A row i base
    mov    %r12, %r11                 # %r11 = A row j base (starts at row 0)
    mov    %r9, %r10                  # %r10 = cursor into C row i

    # ---- beta-scale pass: C[i][0..i] *= beta, in place --------------------
    lea    1(%rbp), %rcx              # count = i+1 elements (columns 0..i)
.Lscale_vec:
    cmp    $4, %rcx
    jb     .Lscale_tail
    vmovupd (%r10), %ymm2
    vmulpd %ymm14, %ymm2, %ymm2      # beta in BOTH lanes now
    vmovupd %ymm2, (%r10)
    add    $32, %r10
    sub    $4, %rcx
    jmp    .Lscale_vec
.Lscale_tail:
    test   %rcx, %rcx                 # explicit zero test (no wraparound)
    jz     .Lscale_done
.Lscale_scalar:
    vmovsd (%r10), %xmm2
    vmulsd %xmm14, %xmm2, %xmm2      # low lane of ymm14 = beta
    vmovsd %xmm2, (%r10)
    add    $8, %r10
    dec    %rcx
    jnz    .Lscale_scalar
.Lscale_done:

    # ---- j loop: j = 0 .. i, i+1 iterations -------------------------------
    mov    %r9, %r10                  # restart cursor at &C[i][0]
    lea    1(%rbp), %rcx              # j counter = i+1
.Ljloop:
    vxorpd %ymm0, %ymm0, %ymm0        # 4-wide vector dot accumulator
    vxorpd %xmm4, %xmm4, %xmm4        # scalar tail dot accumulator
    mov    %r8, %rdi                  # cursor: A row i
    mov    %r11, %rsi                 # cursor: A row j

    # vector k loop: m/4 iterations of 4 doubles
    mov    (%rsp), %rax               # mv = m/4
    test   %rax, %rax
    jz     .Lktail
.Lkvec:
    vmovupd (%rdi), %ymm2             # A[i][k .. k+3]
    vmovupd (%rsi), %ymm3             # A[j][k .. k+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %rsi
    dec    %rax
    jnz    .Lkvec

.Lktail:
    # scalar k tail: m&3 iterations
    mov    8(%rsp), %rax              # mr = m & 3
    test   %rax, %rax
    jz     .Lreduce
.Lkscalar:
    vmovsd (%rdi), %xmm2              # A[i][k]
    vmulsd (%rsi), %xmm2, %xmm2       # A[i][k] * A[j][k]
    vaddsd %xmm2, %xmm4, %xmm4
    add    $8, %rdi
    add    $8, %rsi
    dec    %rax
    jnz    .Lkscalar

.Lreduce:
    # horizontal sum of the 4 lanes of %ymm0 into the low lane of %xmm6
    vextractf128 $1, %ymm0, %xmm6     # xmm6 = lanes 2,3
    vaddpd  %xmm0, %xmm6, %xmm6       # lane0 = l0+l2, lane1 = l1+l3
    vhaddpd %xmm6, %xmm6, %xmm6       # lane0 = (l0+l2)+(l1+l3)
    vaddsd  %xmm4, %xmm6, %xmm6       # + scalar tail part
    vmulsd  %xmm15, %xmm6, %xmm6      # * alpha
    vaddsd  (%r10), %xmm6, %xmm6      # += beta-scaled C[i][j]
    vmovsd  %xmm6, (%r10)

    add    $8, %r10                   # next C element (j+1)
    add    %r13, %r11                 # next A row j
    dec    %rcx
    jnz    .Ljloop

    inc    %rbp
    cmp    %r15, %rbp
    jb     .Louter

    vzeroupper
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
