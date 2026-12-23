# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for each row i and each column j <= i:
#     C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
#
# System V AMD64:  n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
# (The SSE and integer argument classes are assigned independently, so the two
# pointers take the next free integer registers rdx and rcx.)
#
# GNU assembler, AT&T syntax, AVX/AVX2 (no AVX-512, no FMA assumption).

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
    sub    $40, %rsp                  # keeps %rsp 16-byte aligned

    # Stack slots: (%rsp)   = mv = m/4  (vector k iterations)
    #              8(%rsp)  = mr = m&3  (scalar tail count)
    #              16(%rsp) = copy of beta for vbroadcastsd
    mov    %rsi, %r13
    shl    $3, %r13                   # %r13 = A row stride in bytes = m*8
    mov    %rsi, %rax
    shr    $2, %rax
    mov    %rax, (%rsp)               # mv = m / 4
    and    $3, %rsi
    mov    %rsi, 8(%rsp)              # mr = m & 3
    mov    %rdi, %r15                 # %r15 = n (outer loop limit)
    mov    %rdi, %r14
    shl    $3, %r14                   # %r14 = C row stride in bytes = n*8
    mov    %rdx, %rbx                 # %rbx = C base
    mov    %rcx, %r12                 # %r12 = A base
    vmovsd %xmm1, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm14 # %ymm14 = beta broadcast (alpha stays in %xmm0)

    xor    %rbp, %rbp                 # i = 0

.Louter:
    # ---- per-row setup -------------------------------------------------
    imul   %r14, %rbp, %rdx           # i * (n*8)
    imul   %r13, %rbp, %rax           # i * (m*8)
    lea    (%rbx,%rdx), %r10          # %r10 = &C[i][0]
    lea    (%r12,%rax), %r8           # %r8  = A row i base
    mov    %r12, %r11                 # %r11 = A row j base (starts at row 0)

    # ---- beta-scale pass: scale C[i][0 .. i] by beta --------------------
    lea    1(%rbp), %rcx              # count = i+1 (j = 0..i, incl. diagonal)
    cmp    $4, %rcx
    jb     .Lscale_tail
.Lscale_vec:
    vmovupd (%r10), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add    $32, %r10
    sub    $4, %rcx
    cmp    $4, %rcx
    jae    .Lscale_vec
.Lscale_tail:
    test   %rcx, %rcx
    jz     .Lscale_done
.Lscale_scalar:
    vmovsd (%r10), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    add    $8, %r10
    dec    %rcx
    jnz    .Lscale_scalar
.Lscale_done:

    # ---- j loop: j = 0 .. i ---------------------------------------------
    lea    (%rbx,%rdx), %r10          # reset %r10 = &C[i][0]
    lea    1(%rbp), %rcx              # j counter = i+1
.Ljloop:
    vxorpd %ymm0, %ymm0, %ymm0        # vector dot accumulator
    vxorpd %xmm4, %xmm4, %xmm4        # scalar tail accumulator
    mov    %r8, %rdi                  # cursor: A row i
    mov    %r11, %rsi                 # cursor: A row j

    # vector k loop: m/4 iterations of 4 doubles
    mov    (%rsp), %rax               # mv
    test   %rax, %rax
    jz     .Lktail
.Lkvec:
    vmovupd (%rdi), %ymm2             # A[i][k .. k+3]
    vmovupd (%rsi), %ymm3             # A[j][k .. k+3]
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %rsi
    dec    %rax
    jnz    .Lkvec

.Lktail:
    # scalar k tail: m&3 iterations
    mov    8(%rsp), %rax              # mr
    test   %rax, %rax
    jz     .Lreduce
.Lkscalar:
    vmovsd (%rdi), %xmm2              # A[i][k]
    vmulsd (%rsi), %xmm2, %xmm3       # A[i][k] * A[j][k]
    vaddsd %xmm3, %xmm4, %xmm4
    add    $8, %rdi
    add    $8, %rsi
    dec    %rax
    jnz    .Lkscalar

.Lreduce:
    # horizontal sum of the 8 lanes in %ymm0 plus the scalar tail in %xmm4
    vextractf128 $1, %ymm0, %xmm6     # xmm6 = [s4, s5, s6, s7]
    vaddpd  %xmm0, %xmm6, %xmm6       # xmm6 = [s0+s4, s1+s5, s2+s6, s3+s7]
    vhaddpd %xmm6, %xmm6, %xmm7       # xmm7 = [a+b, c+d]
    vhaddpd %xmm7, %xmm7, %xmm6       # xmm6 low = a+b+c+d = full dot product
    vmulsd  %xmm0, %xmm6, %xmm5       # %xmm5 = alpha * dot
    vaddsd  (%r10), %xmm5, %xmm5      # += beta-scaled C[i][j]
    vmovsd  %xmm5, (%r10)

    add    $8, %r10                   # next C element
    add    %r13, %r11                 # next A row j
    dec    %rcx
    jnz    .Ljloop

    inc    %rbp
    cmp    %r15, %rbp
    jb     .Louter

.Ldone:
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
