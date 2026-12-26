# mm3: G = (A*B) * (C*D)
#
#   E = A*B   (ni x nj, used as scratch)
#   F = C*D   (nj x nl, used as scratch)
#   G = E*F   (ni x nl, output only)
#
# All matrices row-major. GNU assembler, AT&T syntax, System V x86-64.
# Uses only AVX (128/256-bit) instructions.

    .text
    .globl mm3
    .type  mm3, @function
    .p2align 4

# ---------------------------------------------------------------------------
# Macro: ZERO dst, len, lbl
#   Zero (len) doubles at address (dst), 4 at a time, scalar tail.
#   Clobbers: rax, rdx, rsi, rbp, ymm6.  Preserves everything else.
# ---------------------------------------------------------------------------
.macro ZERO dst, len, lbl
    mov    \len, %rax
    mov    %rax, %rdx
    shr    $2, %rax            # number of 4-wide blocks
    and    $3, %rdx            # tail count (0..3)
    vpxor  %ymm6, %ymm6, %ymm6
    xor    %esi, %esi          # byte offset
    test   %rax, %rax
    jz     .Zt\lbl
.Zv\lbl:
    vmovupd %ymm6, (\dst,%rsi)
    add    $32, %rsi
    dec    %rax
    jnz    .Zv\lbl
.Zt\lbl:
    test   %rdx, %rdx
    jz     .Zd\lbl
    mov    \len, %rax
    and    $-4, %rax
    shl    $3, %rax            # byte offset of tail
    mov    %rdx, %rbp
.Zs\lbl:
    vmovsd %xmm6, (\dst,%rax)
    add    $8, %rax
    dec    %rbp
    jnz    .Zs\lbl
.Zd\lbl:
.endm

# ---------------------------------------------------------------------------
# Macro: ACC dst, src, len, lbl
#   (dst[i]) += broadcast_value * (src[i])   for i in [0, len)
#   Broadcast value is in %ymm4.  4-wide vector loop plus scalar tail.
#   Clobbers: rax, rdx, rsi, rbp, ymm1, ymm2.  Preserves everything else.
# ---------------------------------------------------------------------------
.macro ACC dst, src, len, lbl
    mov    \len, %rax
    mov    %rax, %rdx
    shr    $2, %rax            # number of 4-wide blocks
    and    $3, %rdx            # tail count (0..3)
    xor    %esi, %esi          # byte offset
    test   %rax, %rax
    jz     .Lt\lbl
.Lv\lbl:
    vmovupd (\src,%rsi), %ymm1
    vmovupd (\dst,%rsi), %ymm2
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (\dst,%rsi)
    add    $32, %rsi
    dec    %rax
    jnz    .Lv\lbl
.Lt\lbl:
    test   %rdx, %rdx
    jz     .Ld\lbl
    mov    \len, %rax
    and    $-4, %rax
    shl    $3, %rax            # byte offset of tail
    mov    %rdx, %rbp
.Ls\lbl:
    vmovsd (\dst,%rax), %xmm2
    vmulsd (\src,%rax), %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (\dst,%rax)
    add    $8, %rax
    dec    %rbp
    jnz    .Ls\lbl
.Ld\lbl:
.endm

# ---------------------------------------------------------------------------
mm3:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r9                 # save E base pointer

    # Stack layout after the 7 pushes (56 bytes):
    #   56(%rsp)  return address
    #   64(%rsp)  A      72(%rsp)  B      80(%rsp)  F
    #   88(%rsp)  C      96(%rsp)  D     104(%rsp)  G
    # r9 still holds E at this point.

    mov    %rdi, %r12          # r12 = ni
    mov    %rsi, %r13          # r13 = nj
    mov    %rdx, %r14          # r14 = nk
    mov    %rcx, %r15          # r15 = nl
    mov    %r8,  %rbx          # rbx = nm

# ------------------------- Phase 1: E = A * B ------------------------------
#   E[i][j] = sum_k A[i][k] * B[k][j]
#   r9  : current row of E        (starts at E base)
#   r10 : current row of A
#   r11 : current row of B        (advances one row per k)
#   rdi : i countdown, rcx : k counter
    mov    64(%rsp), %r10      # r10 = A base (current row of A)
    mov    72(%rsp), %r11      # r11 = B base (current row of B)
    mov    %r12, %rdi          # i = ni
.Li1:
    ZERO   %r9, %r13, 1        # zero E row (length nj)
    xor    %ecx, %ecx          # k = 0
.Lk1:
    vbroadcastsd (%r10,%rcx,8), %ymm4   # ymm4 = A[i][k]
    ACC    %r9, %r11, %r13, 1  # E row += A[i][k] * B row
    lea    (%r11,%r13,8), %r11 # next row of B
    inc    %rcx
    cmp    %r14, %rcx
    jb     .Lk1
    lea    (%r9,%r13,8), %r9   # next row of E
    lea    (%r10,%r14,8), %r10 # next row of A
    dec    %rdi
    jnz    .Li1

# ------------------------- Phase 2: F = C * D ------------------------------
#   F[j][l] = sum_m C[j][m] * D[m][l]
#   r9  : current row of F
#   r10 : current row of C
#   r11 : current row of D        (reset to D base each j; advances per m)
#   rdi : j countdown, rcx : m counter
    mov    80(%rsp), %r9       # r9 = F base (current row of F)
    mov    88(%rsp), %r10      # r10 = C base (current row of C)
    mov    %r13, %rdi          # j = nj
.Li2:
    ZERO   %r9, %r15, 2        # zero F row (length nl)
    mov    96(%rsp), %r11      # r11 = D base (current row of D)
    xor    %ecx, %ecx          # m = 0
.Lk2:
    vbroadcastsd (%r10,%rcx,8), %ymm4   # ymm4 = C[j][m]
    ACC    %r9, %r11, %r15, 2  # F row += C[j][m] * D row
    lea    (%r11,%r15,8), %r11 # next row of D
    inc    %rcx
    cmp    %rbx, %rcx
    jb     .Lk2
    lea    (%r9,%r15,8), %r9   # next row of F
    lea    (%r10,%rbx,8), %r10 # next row of C
    dec    %rdi
    jnz    .Li2

# ------------------------- Phase 3: G = E * F ------------------------------
#   G[i][l] = sum_j E[i][j] * F[j][l]
#   r9  : current row of G
#   r10 : current row of E
#   r11 : current row of F        (reset to F base each i; advances per j)
#   rdi : i countdown, rcx : j counter
    mov    104(%rsp), %r9      # r9 = G base (current row of G)
    mov    (%rsp), %r10        # r10 = E base (saved on stack at entry)
    mov    %r12, %rdi          # i = ni
.Li3:
    ZERO   %r9, %r15, 3        # zero G row (length nl)
    mov    80(%rsp), %r11      # r11 = F base (current row of F)
    xor    %ecx, %ecx          # j = 0
.Lk3:
    vbroadcastsd (%r10,%rcx,8), %ymm4   # ymm4 = E[i][j]
    ACC    %r9, %r11, %r15, 3  # G row += E[i][j] * F row
    lea    (%r11,%r15,8), %r11 # next row of F
    inc    %rcx
    cmp    %r13, %rcx
    jb     .Lk3
    lea    (%r9,%r15,8), %r9   # next row of G
    lea    (%r10,%r13,8), %r10 # next row of E
    dec    %rdi
    jnz    .Li3

    pop    %rax                # discard saved E base
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size mm3, .-mm3
