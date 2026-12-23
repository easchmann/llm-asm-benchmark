# mm3.S — GNU assembler, AT&T syntax, x86-64 System V Linux
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D) via E = A*B, F = C*D, G = E*F.
# All three products use one shared core routine:
#   Z[i][j] = sum_k X[i][k] * Y[k][j]
# implemented row-wise: for each output row, broadcast X[i][k] and do a
# fused multiply-add sweep over the contiguous row of Y[k][:] (AVX, 4 doubles).

    .text
    .globl mm3
    .type  mm3, @function

# ---------------------------------------------------------------------------
# mm_core: internal matmul kernel
#   %rdi = m   (rows of X / rows of Z)
#   %rsi = nK  (inner dimension, row stride of X)
#   %rdx = nJ  (columns of Y / Z, row stride of Y and Z)
#   %rcx = X   (m   x nK)
#   %r8  = Y   (nK  x nJ)
#   %r9  = Z   (m   x nJ)  -- zeroed here, then accumulated
# ---------------------------------------------------------------------------
mm_core:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp                # realign stack (rsp % 16 == 0 at calls)

    movq  %rdx, %rbp              # rbp = nJ
    movq  %rsi, %rbx              # rbx = nK
    movq  %r9,  %r13              # r13 = current Z row pointer
    movq  %rcx, %r14              # r14 = current X row pointer
    movq  %rdi, %r12              # r12 = row loop counter (m)

.Li_loop:
    movq  %rbp, %rsi
    shlq  $3, %rsi                # rsi = rowbytes = nJ * 8

    # ---- zero the current Z row -------------------------------------
    vpxor  %xmm3, %xmm3, %xmm3
    movq   %r13, %rcx
    movq   %rsi, %rdi
    andq   $-32, %rdi             # bytes covered by 32-byte blocks
    jz     .Lzt
.Lzl:
    vmovupd %ymm3, (%rcx)
    addq   $32, %rcx
    subq   $32, %rdi
    jnz    .Lzl
.Lzt:
    movq   %rsi, %rdi
    andq   $31, %rdi              # remaining 0..24 bytes
    jz     .Lzd
.Lztl:
    vmovsd  %xmm3, (%rcx)
    addq   $8, %rcx
    subq   $8, %rdi
    jnz    .Lztl
.Lzd:

    # ---- accumulate over k ------------------------------------------
    movq   %rbx, %r15             # k = nK
    movq   %r8, %rcx              # rcx = current Y row pointer
.Lk_loop:
    vbroadcastsd (%r14), %ymm0    # ymm0 = X[i][k] in all lanes

    movq   %r13, %rdx             # rdx = Z row pointer (fixed during k loop)

    # vector part: 4 doubles at a time
    movq   %rsi, %rdi
    andq   $-32, %rdi
    jz     .Lvd
.Lvl:
    vmulpd  (%rcx), %ymm0, %ymm1  # ymm1 = xb * Y[k][j..j+3]
    vaddpd  (%rdx), %ymm1, %ymm2  # ymm2 = ymm1 + Z[i][j..j+3]
    vmovupd %ymm2, (%rdx)
    addq   $32, %rcx
    addq   $32, %rdx
    subq   $32, %rdi
    jnz    .Lvl
.Lvd:

    # scalar tail: 1..3 doubles
    movq   %rsi, %rdi
    andq   $31, %rdi
    jz     .Lsd
.Lsl:
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq   $8, %rcx
    addq   $8, %rdx
    subq   $8, %rdi
    jnz    .Lsl
.Lsd:
    addq   $8, %r14               # advance X element (X[i][k] -> X[i][k+1])
    decq   %r15
    jnz    .Lk_loop

    addq   %rsi, %r13             # advance Z to next row (row already advanced
    decq   %r12                   #  by nK*8 inside k loop; X pointer likewise)
    jnz    .Li_loop

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

# ---------------------------------------------------------------------------
# mm3
# Args:
#   %rdi = ni  %rsi = nj  %rdx = nk  %rcx = nl  %r8 = nm  %r9 = E
#   stack: A @ rsp+8, B @ +16, F @ +24, C @ +32, D @ +40, G @ +48 (at entry)
# ---------------------------------------------------------------------------
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14                    # after 5 pushes: rsp % 16 == 0

    movq  %rdi, %r14              # r14 = ni  (needed for third product)
    movq  %r9,  %rbp              # rbp = E
    movq  %rsi, %rbx              # rbx = nj
    movq  %rcx, %r12              # r12 = nl
    movq  %r8,  %r13              # r13 = nm

    # ---- E = A * B : mm_core(ni, nk, nj, A, B, E) --------------------
    xchgq %rsi, %rdx              # rsi = nk, rdx = nj
    movq  48(%rsp), %rcx          # A
    movq  56(%rsp), %r8           # B
    # rdi = ni, r9 = E already in place
    call  mm_core

    # ---- F = C * D : mm_core(nj, nm, nl, C, D, F) --------------------
    movq  %rbx, %rdi              # m  = nj
    movq  %r13, %rsi              # nK = nm
    movq  %r12, %rdx              # nJ = nl
    movq  72(%rsp), %rcx          # C
    movq  64(%rsp), %r9           # F (output)
    movq  80(%rsp), %r8           # D
    call  mm_core

    # ---- G = E * F : mm_core(ni, nj, nl, E, F, G) --------------------
    movq  %r14, %rdi              # m  = ni
    movq  %rbx, %rsi              # nK = nj
    movq  %r12, %rdx              # nJ = nl
    movq  %rbp, %rcx              # X  = E
    movq  64(%rsp), %r8           # Y  = F
    movq  88(%rsp), %r9           # Z  = G
    call  mm_core

    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size mm3, .-mm3
