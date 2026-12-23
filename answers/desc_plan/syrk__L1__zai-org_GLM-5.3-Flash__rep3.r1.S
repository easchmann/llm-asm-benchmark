# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for each row i and each column j <= i:
#     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
# Entries above the diagonal of C are left untouched.
#
# System V AMD64: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
# (Integer and FP argument classes are assigned independently, so the two
# pointers take the next free integer registers rdx and rcx.)
#
# GNU assembler, AT&T syntax. Uses plain SSE2 only (guaranteed on any
# x86-64), which is why no vzeroupper is needed. No FMA, no AVX, leaf
# function: no calls anywhere.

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
    sub    $24, %rsp                  # keeps %rsp 16-byte aligned

    # Stack slots: 0(%rsp)  = mv = m/2  (2-wide vector k iterations)
    #              8(%rsp)  = mr = m&1  (scalar tail count, 0 or 1)
    mov    %rsi, %r13
    shl    $3, %r13                   # %r13 = A row stride in bytes = m*8
    mov    %rsi, %rax
    shr    $1, %rax
    mov    %rax, (%rsp)               # mv = m / 2
    and    $1, %rsi
    mov    %rsi, 8(%rsp)              # mr = m & 1
    mov    %rdi, %r15                 # %r15 = n (outer loop limit)
    mov    %rdi, %r14
    shl    $3, %r14                   # %r14 = C row stride in bytes = n*8
    mov    %rdx, %rbx                 # %rbx = C base pointer
    mov    %rcx, %r12                 # %r12 = A base pointer
    # %xmm0 = alpha, %xmm1 = beta are kept live for the whole function.
    xor    %rbp, %rbp                 # i = 0

.Louter:
    # ---- per-row setup -------------------------------------------------
    mov    %rbp, %rdx
    imul   %r14, %rdx                 # i * (n*8)   (two-operand imul)
    mov    %rbp, %rax
    imul   %r13, %rax                 # i * (m*8)
    lea    (%rbx,%rdx), %r10          # %r10 = &C[i][0]
    lea    (%r12,%rax), %r8           # %r8  = A row i base
    mov    %r12, %r11                 # %r11 = A row j base (starts at row 0)

    # ---- beta-scale pass: scale C[i][0 .. i] by beta, in place ---------
    lea    1(%rbp), %rcx              # count = i+1 (exactly j = 0..i)
    cmp    $2, %rcx
    jb     .Lscale_tail
.Lscale_vec:
    movupd (%r10), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%r10)
    add    $16, %r10
    sub    $2, %rcx
    cmp    $2, %rcx
    jae    .Lscale_vec
.Lscale_tail:
    test   %rcx, %rcx                 # explicit zero test (no wraparound)
    jz     .Lscale_done
.Lscale_scalar:
    movsd  (%r10), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, (%r10)
    add    $8, %r10
    dec    %rcx
    jnz    .Lscale_scalar
.Lscale_done:

    # ---- j loop: j = 0 .. i, i+1 iterations ------------------------------
    lea    (%rbx,%rdx), %r10          # reset %r10 = &C[i][0]
    lea    1(%rbp), %rcx              # j counter = i+1
.Ljloop:
    xorpd  %xmm3, %xmm3               # 2-wide vector dot accumulator
    xorpd  %xmm4, %xmm4               # scalar tail dot accumulator
    mov    %r8, %rdi                  # cursor: A row i
    mov    %r11, %rsi                 # cursor: A row j

    # vector k loop: m/2 iterations of 2 doubles
    mov    (%rsp), %rax               # mv = m/2
    test   %rax, %rax
    jz     .Lktail
.Lkvec:
    movupd (%rdi), %xmm5              # A[i][k .. k+1]
    movupd (%rsi), %xmm6              # A[j][k .. k+1]
    mulpd  %xmm5, %xmm6
    addpd  %xmm6, %xmm3
    add    $16, %rdi
    add    $16, %rsi
    dec    %rax
    jnz    .Lkvec

.Lktail:
    # scalar k tail: m&1 iterations
    mov    8(%rsp), %rax              # mr = m & 1
    test   %rax, %rax
    jz     .Lreduce
.Lkscalar:
    movsd  (%rdi), %xmm5              # A[i][k]
    mulsd  (%rsi), %xmm5              # A[i][k] * A[j][k]
    addsd  %xmm5, %xmm4
    add    $8, %rdi
    add    $8, %rsi
    dec    %rax
    jnz    .Lkscalar

.Lreduce:
    # horizontal sum of %xmm3 lanes (low lane = sum of both)
    movhlps %xmm3, %xmm6              # %xmm6 low = high lane of %xmm3
    addsd  %xmm3, %xmm6               # low = full vector dot product
    addsd  %xmm4, %xmm6               # + scalar tail part
    mulsd  %xmm0, %xmm6               # * alpha
    addsd  (%r10), %xmm6              # += beta-scaled C[i][j]
    movsd  %xmm6, (%r10)

    add    $8, %r10                   # next C element (j+1)
    add    %r13, %r11                 # next A row j
    dec    %rcx
    jnz    .Ljloop

    inc    %rbp
    cmp    %r15, %rbp
    jb     .Louter

.Ldone:
    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
