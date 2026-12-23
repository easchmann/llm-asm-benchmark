# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
#   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]          (ni x nk) * (nk x nj)
#   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j] (ni x nj) * (nj x nl)
#
# GNU assembler, AT&T syntax, System V x86-64.
# Only SSE2/AVX instructions are used (no FMA, no AVX-512).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $56, %rsp                 # stable spill area

# Stack args: B = 16(%rbp), C = 24(%rbp), D = 32(%rbp)
# Spill slots:
#    0(%rsp)  D
#    8(%rsp)  B
#   16(%rsp)  C
#   24(%rsp)  alpha
#   32(%rsp)  beta
#   40(%rsp)  ni
#   48(%rsp)  tmp

    mov  16(%rbp), %rax
    mov  %rax, 8(%rsp)             # B
    mov  24(%rbp), %rax
    mov  %rax, 16(%rsp)            # C
    mov  32(%rbp), %rax
    mov  %rax, (%rsp)              # D
    vmovsd %xmm0, 24(%rsp)         # alpha
    vmovsd %xmm1, 32(%rsp)         # beta
    mov  %rdi, 40(%rsp)            # ni
    mov  %r8, 48(%rsp)             # tmp

# ---------------- Phase 1: tmp = alpha * A * B ----------------
# rdi = row counter, rsi = nj (const), rdx = nk (const)
# r8  = running tmp pointer, r9 = current A row, r10 = B base
# r12 = column counter, r11/r13 = k counters, rbx/rax = B pointers
    mov  40(%rsp), %rdi
    mov  8(%rsp), %r10
    mov  48(%rsp), %r8
    vbroadcastsd 24(%rsp), %ymm3   # alpha in all lanes
.Lf1row:
    mov  %rsi, %r12                # j = nj
.Lf1j:
    cmp  $4, %r12
    jl   .Lf1scalar
    mov  %rsi, %rax
    sub  %r12, %rax
    shl  $3, %rax                  # column-block offset in bytes
    lea  (%r10,%rax), %rbx         # &B[0][j]
    vxorpd %ymm0, %ymm0, %ymm0     # acc = 0
    mov  %rdx, %r11
.Lf1k:
    dec  %r11
    vbroadcastsd (%r9,%r11,8), %ymm1   # A[i][k]
    vmulpd (%rbx), %ymm1, %ymm2        # A[i][k] * B[k][j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0
    lea  (%rbx,%rsi,8), %rbx           # next B row (stride nj)
    jnz  .Lf1k
    vmulpd %ymm3, %ymm0, %ymm0         # * alpha
    vmovupd %ymm0, (%r8)
    add  $32, %r8
    sub  $4, %r12
    jmp  .Lf1j
.Lf1scalar:
    test %r12, %r12
    jz   .Lf1rowend
    mov  %rsi, %rax
    sub  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rbx             # &B[0][j]
.Lf1souter:
    vxorpd %xmm0, %xmm0, %xmm0
    mov  %rdx, %r13
    mov  %rbx, %rax                    # &B[0][j] for this j
.Lf1sk:
    dec  %r13
    vmovsd (%r9,%r13,8), %xmm1         # A[i][k]
    vmulsd (%rax), %xmm1, %xmm2        # * B[k][j]
    vaddsd %xmm2, %xmm0, %xmm0
    lea  (%rax,%rsi,8), %rax           # next B row (stride nj)
    jnz  .Lf1sk
    vmulsd %xmm3, %xmm0, %xmm0         # * alpha
    vmovsd %xmm0, (%r8)
    add  $8, %r8
    add  $8, %rbx                      # next column of B row 0
    dec  %r12
    jnz  .Lf1souter
.Lf1rowend:
    lea  (%r9,%rdx,8), %r9             # next A row (stride nk*8 bytes)
    dec  %rdi
    jnz  .Lf1row

# ---------------- Phase 2: D = beta*D + tmp*C ----------------
# rdi = row counter, rsi = nj (const), rcx = nl (const)
# r8 = running D pointer, r9 = current tmp row, r10 = C base
    mov  40(%rsp), %rdi
    mov  (%rsp), %r8
    mov  48(%rsp), %r9
    mov  16(%rsp), %r10
    vbroadcastsd 32(%rsp), %ymm3   # beta in all lanes
.Lf2row:
    mov  %rcx, %r12                # j = nl
.Lf2j:
    cmp  $4, %r12
    jl   .Lf2scalar
    vmovupd (%r8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0     # beta * D[i][j..j+3]
    mov  %rcx, %rax
    sub  %r12, %rax
    shl  $3, %rax                  # column-block offset in bytes
    lea  (%r10,%rax), %rbx         # &C[0][j]
    mov  %rsi, %r11
.Lf2k:
    dec  %r11
    vbroadcastsd (%r9,%r11,8), %ymm1   # tmp[i][k]
    vmulpd (%rbx), %ymm1, %ymm2        # tmp[i][k] * C[k][j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0
    lea  (%rbx,%rcx,8), %rbx           # next C row (stride nl)
    jnz  .Lf2k
    vmovupd %ymm0, (%r8)
    add  $32, %r8
    sub  $4, %r12
    jmp  .Lf2j
.Lf2scalar:
    test %r12, %r12
    jz   .Lf2rowend
    mov  %rcx, %rax
    sub  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rbx             # &C[0][j]
.Lf2souter:
    vmovsd (%r8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0         # beta * D[i][j]
    mov  %rsi, %r13
    mov  %rbx, %rax                    # &C[0][j] for this j
.Lf2sk:
    dec  %r13
    vmovsd (%r9,%r13,8), %xmm1         # tmp[i][k]
    vmulsd (%rax), %xmm1, %xmm2        # * C[k][j]
    vaddsd %xmm2, %xmm0, %xmm0
    lea  (%rax,%rcx,8), %rax           # next C row (stride nl)
    jnz  .Lf2sk
    vmovsd %xmm0, (%r8)
    add  $8, %r8
    add  $8, %rbx                      # next column of C row 0
    dec  %r12
    jnz  .Lf2souter
.Lf2rowend:
    lea  (%r9,%rsi,8), %r9             # next tmp row (stride nj*8 bytes)
    dec  %rdi
    jnz  .Lf2row

    vzeroupper
    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm2, .-mm2
