# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX + AVX2 + FMA3 (no AVX-512).

    .text
    .globl gemver
    .type  gemver, @function
    .align 16
gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                 # keep rsp 16-byte aligned

    # Register map (callee-saved):
    #   rbp = n, rbx = A, xmm8 = alpha, xmm9 = beta
    mov  %rdi, %rbp               # n
    mov  %rsi, %rbx               # A
    vmovapd %xmm0, %xmm8          # alpha (xmm0/ymm0 gets reused later)
    vmovapd %xmm1, %xmm9          # beta  (xmm1/ymm1 gets reused later)

    mov  $0, %eax
    vxorpd %xmm10, %xmm10, %xmm10 # (scratch cleanliness not required; kept minimal)
    mov  %rax, %rax               # noop, keeps eax defined

# ---------------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------------------
    mov  %rdx, %r13               # u1
    mov  %r8,  %r12               # u2
    mov  %rcx, %r14               # v1
    mov  %r9,  %r15               # v2
    mov  %rbx, %r8                # A row cursor (row i)
    mov  %rbp, %r10               # i counter

.Lp1_outer:
    vmovsd  (%r13), %xmm6         # u1[i]
    add     $8, %r13
    vbroadcastsd %xmm6, %ymm1
    vmovsd  (%r12), %xmm7         # u2[i]
    add     $8, %r12
    vbroadcastsd %xmm7, %ymm2

    mov  %r14, %rcx               # v1 cursor
    mov  %r15, %rdx               # v2 cursor
    mov  %r8,  %rax               # A row element cursor

    mov  %rbp, %rsi
    shr  $2, %rsi                 # n >> 2
    test %rsi, %rsi
    jz   .Lp1_vecdone
.Lp1_vec:
    vmovupd (%rcx), %ymm3         # v1[j..j+3]
    vmovupd (%rdx), %ymm4         # v2[j..j+3]
    vmovupd (%rax), %ymm5         # A[i][j..j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm5   # += u1[i]*v1
    vfmadd231pd %ymm4, %ymm2, %ymm5   # += u2[i]*v2
    vmovupd %ymm5, (%rax)
    add  $32, %rcx
    add  $32, %rdx
    add  $32, %rax
    dec  %rsi
    jnz  .Lp1_vec
.Lp1_vecdone:
    mov  %rbp, %rdi
    and  $3, %rdi                 # n & 3
    test %rdi, %rdi
    jz   .Lp1_taildone
.Lp1_tail:
    vmovsd  (%rax), %xmm5         # A[i][j]
    vmovsd  (%rcx), %xmm4         # v1[j]
    vmovsd  (%rdx), %xmm3         # v2[j]
    vfmadd231sd %xmm4, %xmm6, %xmm5   # += u1[i]*v1[j]
    vfmadd231sd %xmm3, %xmm7, %xmm5   # += u2[i]*v2[j]
    vmovsd  %xmm5, (%rax)
    add  $8, %rax
    add  $8, %rcx
    add  $8, %rdx
    dec  %rdi
    jnz  .Lp1_tail
.Lp1_taildone:
    lea  (%r8,%rbp,8), %r8        # next A row
    dec  %r10
    jnz  .Lp1_outer

# ---------------------------------------------------------------------------
# Phase 2: x[i] += beta * A[j][i] * y[j]
# traversed j-outer / i-inner so all memory access is unit-stride;
# for each x[i] the additions still happen in increasing-j order,
# matching the reference summation order exactly.
# ---------------------------------------------------------------------------
    mov  80(%rsp), %rax           # y
    mov  %rbx, %r14               # A row cursor (row j)
    mov  %rbp, %r10               # j counter

.Lp2_outer:
    vmovsd  (%rax), %xmm0         # y[j]
    vmulsd  %xmm0, %xmm9, %xmm2   # beta * y[j]
    vbroadcastsd %xmm2, %ymm0

    mov  %r14, %rcx               # A row j cursor
    mov  72(%rsp), %r11           # x base

    mov  %rbp, %rsi
    shr  $2, %rsi
    test %rsi, %rsi
    jz   .Lp2_vecdone
.Lp2_vec:
    vmovupd (%rcx), %ymm3         # A[j][i..i+3]
    vmovupd (%r11), %ymm4         # x[i..i+3]
    vfmadd231pd %ymm3, %ymm0, %ymm4   # x += (beta*y[j]) * A
    vmovupd %ymm4, (%r11)
    add  $32, %rcx
    add  $32, %r11
    dec  %rsi
    jnz  .Lp2_vec
.Lp2_vecdone:
    mov  %rbp, %rdi
    and  $3, %rdi
    test %rdi, %rdi
    jz   .Lp2_taildone
.Lp2_tail:
    vmovsd  (%rcx), %xmm3         # A[j][i]
    vmovsd  (%r11), %xmm4         # x[i]
    vfmadd231sd %xmm3, %xmm2, %xmm4   # x += (beta*y[j]) * A
    vmovsd  %xmm4, (%r11)
    add  $8, %rcx
    add  $8, %r11
    dec  %rdi
    jnz  .Lp2_tail
.Lp2_taildone:
    lea  (%r14,%rbp,8), %r14      # next A row
    add  $8, %rax                 # next y[j]
    dec  %r10
    jnz  .Lp2_outer

# ---------------------------------------------------------------------------
# Phase 3: x[i] += z[i]
# ---------------------------------------------------------------------------
    mov  72(%rsp), %rax           # x
    mov  88(%rsp), %rcx           # z
    mov  %rbp, %r10
.Lp3:
    vmovsd  (%rax), %xmm0
    vaddsd  (%rcx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add  $8, %rax
    add  $8, %rcx
    dec  %r10
    jnz  .Lp3

# ---------------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
# ---------------------------------------------------------------------------
    vbroadcastsd %xmm8, %ymm0     # alpha broadcast
    mov  %rbx, %r11               # A row cursor (row i)
    mov  64(%rsp), %r9            # w
    mov  %rbp, %r10               # i counter

.Lp4_outer:
    vxorpd %ymm1, %ymm1, %ymm1    # vector accumulator
    vxorpd %xmm5, %xmm5, %xmm5    # scalar accumulator for tail
    mov  %r11, %rcx               # A row element cursor
    mov  72(%rsp), %rax           # x base

    mov  %rbp, %rsi
    shr  $2, %rsi
    test %rsi, %rsi
    jz   .Lp4_vecdone
.Lp4_vec:
    vmovupd (%rcx), %ymm3         # A[i][j..j+3]
    vmovupd (%rax), %ymm4         # x[j..j+3]
    vfmadd231pd %ymm4, %ymm3, %ymm1   # acc += A * x
    add  $32, %rcx
    add  $32, %rax
    dec  %rsi
    jnz  .Lp4_vec
.Lp4_vecdone:
    mov  %rbp, %rdi
    and  $3, %rdi
    test %rdi, %rdi
    jz   .Lp4_taildone
.Lp4_tail:
    vmovsd  (%rcx), %xmm3         # A[i][j]
    vmovsd  (%rax), %xmm4         # x[j]
    vfmadd231sd %xmm4, %xmm3, %xmm5   # tail_acc += A * x
    add  $8, %rcx
    add  $8, %rax
    dec  %rdi
    jnz  .Lp4_tail
.Lp4_taildone:
    # horizontal reduction of ymm1 (4 lanes) + tail, then scale by alpha
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # both lanes = sum of 4 vector lanes
    vaddsd  %xmm5, %xmm1, %xmm1   # + tail sum
    vmulsd  %xmm8, %xmm1, %xmm1   # * alpha
    vmovsd  (%r9), %xmm4
    vaddsd  %xmm1, %xmm4, %xmm4   # w[i] += alpha * sum
    vmovsd  %xmm4, (%r9)
    lea  (%r11,%rbp,8), %r11      # next A row
    add  $8, %r9                  # next w[i]
    dec  %r10
    jnz  .Lp4_outer

# ---------------------------------------------------------------------------
# Epilogue
# ---------------------------------------------------------------------------
    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemver, .-gemver
