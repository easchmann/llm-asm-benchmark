    .text
    .globl mm3
    .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Stack frame (relative to rbp):
#   rbp+16 : A     rbp+24 : B     rbp+32 : F
#   rbp+40 : C     rbp+48 : D     rbp+56 : G
#   rbp-48 : E base pointer (saved)
#
# Callee-saved register usage:
#   rbx = ni, r12 = nj, r13 = nk, r14 = nl, r15 = nm
#
# Algorithm:
#   Phase 1: E = A * B            (ni x nj, built row-wise with rank-1 updates)
#   Phase 2: F = C * D            (nj x nl, built row-wise with rank-1 updates)
#   Phase 3: G = E * F            (ni x nl, built row-wise with rank-1 updates)
#
# Inner loops use AVX2/FMA: vectorized over the column index with 4-wide
# doubles (ymm), plus a scalar tail for the last (nj mod 4) / (nl mod 4)
# columns.

mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    # Save sizes in callee-saved registers
    mov    %rdi, %rbx              # ni
    mov    %rsi, %r12              # nj
    mov    %rdx, %r13              # nk
    mov    %rcx, %r14              # nl
    mov    %r8,  %r15              # nm
    mov    %r9,  -48(%rbp)         # save E base pointer

# ---------------------------------------------------------------------
# Phase 1: E = A * B
#   For each row i of A/E: zero E row, then for each k add
#   A[i][k] * B row k into E row i.
# ---------------------------------------------------------------------
    xor    %edi, %edi              # i = 0
.Lp1_i:
    cmp    %rbx, %rdi
    jae    .Lphase2

    # rsi = A + i*nk
    mov    %rdi, %rax
    imul   %r13, %rax
    shl    $3, %rax
    add    16(%rbp), %rax
    mov    %rax, %rsi

    # r8 = E + i*nj
    mov    %rdi, %rax
    imul   %r12, %rax
    shl    $3, %rax
    add    -48(%rbp), %rax
    mov    %rax, %r8

    # Zero E row i (nj doubles)
    mov    %r12, %rcx
.Lp1_zero:
    movq   $0, -8(%r8,%rcx,8)
    dec    %rcx
    jnz    .Lp1_zero

    xor    %edx, %edx              # k = 0
.Lp1_k:
    cmp    %r13, %rdx
    jae    .Lp1_kend

    vbroadcastsd (%rsi,%rdx,8), %ymm0     # a = A[i][k]

    # r9 = B + k*nj
    mov    %rdx, %rax
    imul   %r12, %rax
    shl    $3, %rax
    add    24(%rbp), %rax
    mov    %rax, %r9

    # Vector part: 4 doubles at a time
    mov    %r12, %rax
    shr    $2, %rax
    je     .Lp1_tail
    mov    %r8, %rcx               # ptr into E row
    mov    %r9, %r10               # ptr into B row
.Lp1_vj:
    vmovupd (%rcx), %ymm1
    vfmadd231pd (%r10), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    add    $32, %rcx
    add    $32, %r10
    dec    %rax
    jnz    .Lp1_vj

.Lp1_tail:
    # Scalar tail: indices nj & ~3 .. nj-1
    mov    %r12, %rcx
    and    $-4, %rcx
    mov    %r12, %rax
    and    $3, %rax
    je     .Lp1_knext
.Lp1_tj:
    vmovsd (%r8,%rcx,8), %xmm1
    vfmadd231sd (%r9,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%r8,%rcx,8)
    inc    %rcx
    dec    %rax
    jnz    .Lp1_tj

.Lp1_knext:
    inc    %rdx
    jmp    .Lp1_k
.Lp1_kend:
    inc    %rdi
    jmp    .Lp1_i

# ---------------------------------------------------------------------
# Phase 2: F = C * D
#   For each row i of C/F: zero F row, then for each m add
#   C[i][m] * D row m into F row i.
# ---------------------------------------------------------------------
.Lphase2:
    xor    %edi, %edi              # i = 0
.Lp2_i:
    cmp    %r12, %rdi
    jae    .Lphase3

    # rsi = C + i*nm
    mov    %rdi, %rax
    imul   %r15, %rax
    shl    $3, %rax
    add    40(%rbp), %rax
    mov    %rax, %rsi

    # r8 = F + i*nl
    mov    %rdi, %rax
    imul   %r14, %rax
    shl    $3, %rax
    add    32(%rbp), %rax
    mov    %rax, %r8

    # Zero F row i (nl doubles)
    mov    %r14, %r10
.Lp2_zero:
    movq   $0, -8(%r8,%r10,8)
    dec    %r10
    jnz    .Lp2_zero

    xor    %edx, %edx              # m = 0
.Lp2_k:
    cmp    %r15, %rdx
    jae    .Lp2_kend

    vbroadcastsd (%rsi,%rdx,8), %ymm0     # c = C[i][m]

    # r9 = D + m*nl
    mov    %rdx, %rax
    imul   %r14, %rax
    shl    $3, %rax
    add    48(%rbp), %rax
    mov    %rax, %r9

    # Vector part
    mov    %r14, %rax
    shr    $2, %rax
    je     .Lp2_tail
    mov    %r8, %rcx
    mov    %r9, %r10
.Lp2_vj:
    vmovupd (%rcx), %ymm1
    vfmadd231pd (%r10), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    add    $32, %rcx
    add    $32, %r10
    dec    %rax
    jnz    .Lp2_vj

.Lp2_tail:
    mov    %r14, %rcx
    and    $-4, %rcx
    mov    %r14, %rax
    and    $3, %rax
    je     .Lp2_knext
.Lp2_tj:
    vmovsd (%r8,%rcx,8), %xmm1
    vfmadd231sd (%r9,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%r8,%rcx,8)
    inc    %rcx
    dec    %rax
    jnz    .Lp2_tj

.Lp2_knext:
    inc    %rdx
    jmp    .Lp2_k
.Lp2_kend:
    inc    %rdi
    jmp    .Lp2_i

# ---------------------------------------------------------------------
# Phase 3: G = E * F
#   For each row i of E/G: zero G row, then for each j add
#   E[i][j] * F row j into G row i.
# ---------------------------------------------------------------------
.Lphase3:
    xor    %edi, %edi              # i = 0
.Lp3_i:
    cmp    %rbx, %rdi
    jae    .Ldone

    # r8 = G + i*nl
    mov    %rdi, %rax
    imul   %r14, %rax
    shl    $3, %rax
    add    56(%rbp), %rax
    mov    %rax, %r8

    # rsi = E + i*nj
    mov    %rdi, %rax
    imul   %r12, %rax
    shl    $3, %rax
    add    -48(%rbp), %rax
    mov    %rax, %rsi

    # Zero G row i (nl doubles)
    mov    %r14, %rcx
.Lp3_zero:
    movq   $0, -8(%r8,%rcx,8)
    dec    %rcx
    jnz    .Lp3_zero

    # r9 = F base; r11 = F row stride in bytes (nl*8)
    mov    32(%rbp), %r9
    mov    %r14, %r11
    shl    $3, %r11

    xor    %edx, %edx              # j = 0
.Lp3_j:
    cmp    %r12, %rdx
    jae    .Lp3_jend

    vbroadcastsd (%rsi,%rdx,8), %ymm0     # e = E[i][j]

    # Vector part
    mov    %r14, %rax
    shr    $2, %rax
    je     .Lp3_tail
    mov    %r8, %rcx
    mov    %r9, %r10
.Lp3_vj:
    vmovupd (%rcx), %ymm1
    vfmadd231pd (%r10), %ymm0, %ymm1
    vmovupd %ymm1, (%rcx)
    add    $32, %rcx
    add    $32, %r10
    dec    %rax
    jnz    .Lp3_vj

.Lp3_tail:
    mov    %r14, %rcx
    and    $-4, %rcx
    mov    %r14, %rax
    and    $3, %rax
    je     .Lp3_jnext
.Lp3_tj:
    vmovsd (%r8,%rcx,8), %xmm1
    vfmadd231sd (%r9,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%r8,%rcx,8)
    inc    %rcx
    dec    %rax
    jnz    .Lp3_tj

.Lp3_jnext:
    add    %r11, %r9               # advance to next F row
    inc    %rdx
    jmp    .Lp3_j
.Lp3_jend:
    inc    %rdi
    jmp    .Lp3_i

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size  mm3, .-mm3
