    .text
    .globl mm2
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Stage 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# Stage 2: D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# Registers:
#   rbx  = B base            r12 = C base
#   r13  = D row pointer     r14 = tmp row pointer
#   r15  = A row pointer     r10 = row counter i (shared by both stages)
#   r9   = 8*nj (B/tmp row stride)
#   rax  = 8*nk (stage 1) / 8*nl (stage 2) stride
#   ymm14 = broadcast beta   ymm15 = broadcast alpha
# Stack frame (rsp-relative after prologue):
#   0(%rsp)  = alpha         8(%rsp)  = beta
#   16(%rsp) = nj            24(%rsp) = nk         32(%rsp) = nl
#   40(%rsp) = tmp saved     48(%rsp) = ni saved
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    # capture arguments
    mov    %r8, 40(%rsp)          # tmp
    mov    %rdi, 48(%rsp)         # ni
    mov    %rsi, 16(%rsp)         # nj
    mov    %rdx, 24(%rsp)         # nk
    mov    %rcx, 32(%rsp)         # nl
    vmovsd %xmm0, %xmm0, (%rsp)   # alpha
    vmovsd %xmm1, %xmm1, 8(%rsp)  # beta

    mov    %r8,  %r14             # tmp row pointer
    mov    %r9,  %r15             # A row pointer
    mov    16(%rbp), %rbx         # B
    mov    24(%rbp), %r12         # C
    mov    32(%rbp), %r13         # D

    # broadcast alpha and beta once; ymm14/ymm15 are never clobbered
    vbroadcastsd (%rsp), %ymm15
    vbroadcastsd 8(%rsp), %ymm14

    shl    $3, %rsi               # rsi = 8*nj
    mov    %rsi, %r9              # r9  = B row stride / tmp row stride (bytes)
    shl    $3, %rdx               # rdx = 8*nk
    mov    %rdx, %rax             # rax = A row stride (bytes)
    mov    %rdi, %r10             # row counter i = ni

# ---------------- Stage 1: tmp = alpha * A * B ----------------
.row1:
    mov    16(%rsp), %rcx
    shr    $2, %rcx               # number of full 4-column blocks
    mov    16(%rsp), %rdx
    and    $3, %rdx               # tail column count (0..3)
    xor    %esi, %esi             # rsi = byte column offset j0*8

    test   %rcx, %rcx
    jz     .Ltail1
.Lblock1:
    vxorps %ymm0, %ymm0, %ymm0    # accumulator
    mov    %r15, %rdi             # scalar cursor over A[i][k]
    mov    %rbx, %r8
    add    %rsi, %r8              # r8 = &B[k][j0]
    mov    24(%rsp), %r11         # k = nk
.Lk1:
    vbroadcastsd (%rdi), %ymm1    # A[i][k]
    vmulpd (%r8), %ymm1, %ymm1    # * B[k][j0..j0+3]
    vaddpd %ymm1, %ymm0, %ymm0
    add    $8, %rdi
    add    %r9, %r8               # next row of B
    dec    %r11
    jnz    .Lk1
    vmulpd %ymm15, %ymm0, %ymm0   # * alpha
    vmovupd %ymm0, (%r14,%rsi)
    add    $32, %rsi
    dec    %rcx
    jnz    .Lblock1

.Ltail1:
    test   %rdx, %rdx
    jz     .Lrow1end
.Ltailcol1:
    vxorps %xmm0, %xmm0, %xmm0
    mov    %r15, %rdi
    mov    %rbx, %r8
    add    %rsi, %r8              # r8 = &B[k][j]
    mov    24(%rsp), %r11         # k = nk
.Lkt1:
    vmovsd (%rdi), %xmm1          # A[i][k]
    vmulsd (%r8), %xmm1, %xmm1    # * B[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    %r9, %r8
    dec    %r11
    jnz    .Lkt1
    vmulsd (%rsp), %xmm0, %xmm0   # * alpha
    vmovsd %xmm0, %xmm0, (%r14,%rsi)
    add    $8, %rsi
    dec    %rdx
    jnz    .Ltailcol1

.Lrow1end:
    add    %rax, %r15             # next A row
    add    %r9,  %r14             # next tmp row
    dec    %r10
    jnz    .Lrow1

# ---------------- Stage 2: D = beta*D + tmp*C ----------------
    mov    40(%rsp), %r14         # reset tmp to base
    mov    48(%rsp), %r10         # row counter i = ni
    mov    32(%rsp), %rax
    shl    $3, %rax               # rax = 8*nl: C row stride and D row advance

.Lrow2:
    # (a) scale whole existing D row by beta (covers all columns incl. tail)
    mov    32(%rsp), %rcx
    shr    $2, %rcx
    mov    32(%rsp), %rdx
    and    $3, %rdx
    xor    %esi, %esi
    test   %rcx, %rcx
    jz     .Lscaletail
.Lscaleblk:
    vmovupd (%r13,%rsi), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0   # * beta
    vmovupd %ymm0, (%r13,%rsi)
    add    $32, %rsi
    dec    %rcx
    jnz    .Lscaleblk
.Lscaletail:
    test   %rdx, %rdx
    jz     .Laccstart
.Lscaletcol:
    vmovsd (%r13,%rsi), %xmm0
    vmulsd 8(%rsp), %xmm0, %xmm0  # * beta
    vmovsd %xmm0, %xmm0, (%r13,%rsi)
    add    $8, %rsi
    dec    %rdx
    jnz    .Lscaletcol

.Laccstart:
    # (b) accumulate tmp*C into the already beta-scaled D row
    mov    32(%rsp), %rcx
    shr    $2, %rcx
    mov    32(%rsp), %rdx
    and    $3, %rdx
    xor    %esi, %esi
    test   %rcx, %rcx
    jz     .Ltailacc
.Laccblk:
    vxorps %ymm0, %ymm0, %ymm0
    mov    %r14, %rdi             # scalar cursor over tmp[i][k]
    mov    %r12, %r8
    add    %rsi, %r8              # r8 = &C[k][j0]
    mov    16(%rsp), %r11         # k = nj
.Lk2:
    vbroadcastsd (%rdi), %ymm1    # tmp[i][k]
    vmulpd (%r8), %ymm1, %ymm1    # * C[k][j0..j0+3]
    vaddpd %ymm1, %ymm0, %ymm0
    add    $8, %rdi
    add    %rax, %r8              # next row of C
    dec    %r11
    jnz    .Lk2
    vmovupd (%r13,%rsi), %ymm1    # beta-scaled D block
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rsi)
    add    $32, %rsi
    dec    %rcx
    jnz    .Laccblk

.Ltailacc:
    test   %rdx, %rdx
    jz     .Lrow2end
.Ltailcol2:
    vxorps %xmm0, %xmm0, %xmm0
    mov    %r14, %rdi
    mov    %r12, %r8
    add    %rsi, %r8              # r8 = &C[k][j]
    mov    16(%rsp), %r11         # k = nj
.Lkt2:
    vmovsd (%rdi), %xmm1          # tmp[i][k]
    vmulsd (%r8), %xmm1, %xmm1    # * C[k][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    %rax, %r8
    dec    %r11
    jnz    .Lkt2
    vaddsd (%r13,%rsi), %xmm0, %xmm0  # += beta-scaled D[i][j]
    vmovsd %xmm0, %xmm0, (%r13,%rsi)
    add    $8, %rsi
    dec    %rdx
    jnz    .Ltailcol2

.Lrow2end:
    add    %rax, %r13             # next D row
    add    %r9,  %r14             # next tmp row
    dec    %r10
    jnz    .Lrow2

    vzeroupper
    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
