# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64, GNU as, AT&T syntax. Uses AVX/AVX2 (no FMA3, no AVX-512).

    .text
    .globl  gemver
    .type   gemver, @function

# Arg map on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z

# Stack locals (rsp-relative after prologue):
#   [rsp+0]  alpha    [rsp+8]  beta
#   [rsp+16] u1       [rsp+24] v1
#   [rsp+32] u2       [rsp+40] v2
#   [rsp+48] y        [rsp+56] z
#   [rsp+64] w        [rsp+72] x

gemver:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 88                     # rsp stays 16-byte aligned

    # ---- stash arguments ----
    movsd   [rsp+0], xmm0               # alpha
    movsd   [rsp+8], xmm1               # beta
    mov     [rsp+16], rdx               # u1
    mov     [rsp+24], rcx               # v1
    mov     [rsp+32], r8                # u2
    mov     [rsp+40], r9                # v2
    mov     rax, [rbp+32]
    mov     [rsp+48], rax               # y
    mov     rax, [rbp+40]
    mov     [rsp+56], rax               # z
    mov     r15, [rbp+16]               # w  (persistent, +8 per row)
    mov     rax, [rbp+24]
    mov     r14, rax                    # x  (persistent base)
    mov     [rsp+72], rax
    mov     rbx, rsi                    # A  (persistent base)
    mov     r12, rdi                    # n  (persistent)
    mov     r13, rdi
    shl     r13, 3                      # r13 = n*8 = row stride in bytes

# =====================================================================
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (row-wise, vectorized)
# =====================================================================
    mov     rcx, r12                    # row counter i = n
    mov     rdx, [rsp+16]               # u1 ptr
    mov     r9,  [rsp+32]               # u2 ptr
    mov     rsi, rbx                    # current A row base
.Lp1_row:
    vbroadcastsd ymm2, qword ptr [rdx]   # u1[i] in all lanes
    vbroadcastsd ymm3, qword ptr [r9]    # u2[i] in all lanes
    mov     r10, [rsp+24]               # v1 base (fresh per row)
    mov     rdi, [rsp+40]               # v2 base (fresh per row)
    mov     r11, r12
    and     r11, -4                     # full = n & ~3
    test    r11, r11
    jz      .Lp1_t2
.Lp1_vec:
    vmovupd ymm0, [rsi]
    vmulpd  ymm4, ymm2, [r10]
    vmulpd  ymm5, ymm3, [rdi]
    vaddpd  ymm4, ymm4, ymm5
    vaddpd  ymm0, ymm0, ymm4
    vmovupd [rsi], ymm0
    add     rsi, 32
    add     r10, 32
    add     rdi, 32
    sub     r11, 4
    jnz     .Lp1_vec
.Lp1_t2:
    mov     rax, r12
    and     rax, 3
.Lp1_t2loop:
    cmp     rax, 2
    jb      .Lp1_t1
    vmovupd xmm0, [rsi]
    vmulpd  xmm1, xmm2, [r10]
    vmulpd  xmm5, xmm3, [rdi]
    vaddpd  xmm1, xmm1, xmm5
    vaddpd  xmm0, xmm0, xmm1
    vmovupd [rsi], xmm0
    add     rsi, 16
    add     r10, 16
    add     rdi, 16
    sub     rax, 2
    jnz     .Lp1_t2loop
.Lp1_t1:
    test    rax, rax
    jz      .Lp1_next
    vmovsd  xmm0, [rsi]
    vmovsd  xmm1, [r10]
    mulsd   xmm1, xmm2
    vmovsd  xmm5, [rdi]
    mulsd   xmm5, xmm3
    addsd   xmm1, xmm5
    addsd   xmm0, xmm1
    vmovsd  [rsi], xmm0
.Lp1_next:
    add     rdx, 8                      # u1 -> next element
    add     r9,  8                      # u2 -> next element
    dec     rcx
    jnz     .Lp1_row                    # rsi already at next row base

# =====================================================================
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Transpose-free form: for each j, add (beta*y[j]) * row_j(A) into x.
# =====================================================================
    mov     rcx, r12                    # j counter = n
    mov     rsi, rbx                    # current A row base
    mov     rdx, [rsp+48]               # y ptr
.Lp2_row:
    movsd   xmm2, [rdx]                 # y[j]
    movsd   xmm1, [rsp+8]
    mulsd   xmm2, xmm1                  # scale = beta*y[j]
    vbroadcastsd ymm2, xmm2             # broadcast scale (AVX2 reg form)
    mov     rdi, r14                    # x ptr (reset per row j)
    mov     r11, r12
    and     r11, -4
    test    r11, r11
    jz      .Lp2_t2
.Lp2_vec:
    vmovupd ymm0, [rdi]
    vmulpd  ymm1, ymm2, [rsi]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [rdi], ymm0
    add     rdi, 32
    add     rsi, 32
    sub     r11, 4
    jnz     .Lp2_vec
.Lp2_t2:
    mov     rax, r12
    and     rax, 3
.Lp2_t2loop:
    cmp     rax, 2
    jb      .Lp2_t1
    vmovupd xmm0, [rdi]
    vmulpd  xmm1, xmm2, [rsi]
    vaddpd  xmm0, xmm0, xmm1
    vmovupd [rdi], xmm0
    add     rdi, 16
    add     rsi, 16
    sub     rax, 2
    jnz     .Lp2_t2loop
.Lp2_t1:
    test    rax, rax
    jz      .Lp2_next
    vmovsd  xmm0, [rsi]
    mulsd   xmm0, xmm2                  # A[j][i] * (beta*y[j])
    addsd   xmm0, [rdi]                 # + x[i]
    vmovsd  [rdi], xmm0
.Lp2_next:
    add     rdx, 8                      # y -> next element
    dec     rcx
    jnz     .Lp2_row                    # rsi already at next row base

# =====================================================================
# Phase 3: x[i] += z[i]
# =====================================================================
    mov     rsi, r14                    # x
    mov     rdx, [rsp+56]               # z
    mov     r11, r12
    and     r11, -4
    test    r11, r11
    jz      .Lp3_t2
.Lp3_vec:
    vmovupd ymm0, [rsi]
    vaddpd  ymm0, ymm0, [rdx]
    vmovupd [rsi], ymm0
    add     rsi, 32
    add     rdx, 32
    sub     r11, 4
    jnz     .Lp3_vec
.Lp3_t2:
    mov     rax, r12
    and     rax, 3
.Lp3_t2loop:
    cmp     rax, 2
    jb      .Lp3_t1
    vmovupd xmm0, [rsi]
    vaddpd  xmm0, xmm0, [rdx]
    vmovupd [rsi], xmm0
    add     rsi, 16
    add     rdx, 16
    sub     rax, 2
    jnz     .Lp3_t2loop
.Lp3_t1:
    test    rax, rax
    jz      .Lp3_done
    movsd   xmm0, [rsi]
    addsd   xmm0, [rdx]
    vmovsd  [rsi], xmm0
.Lp3_done:

# =====================================================================
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
# =====================================================================
    mov     rcx, r12                    # row counter i = n
    mov     rsi, rbx                    # current A row base
.Lp4_row:
    vxorpd  ymm3, ymm3, ymm3            # 4-wide accumulator (fresh)
    vxorpd  xmm4, xmm4, xmm4            # scalar-tail accumulator (fresh)
    mov     rdi, r14                    # x ptr (reset per row)
    mov     r11, r12
    and     r11, -4
    test    r11, r11
    jz      .Lp4_t2
.Lp4_vec:
    vmovupd ymm0, [rsi]
    vmulpd  ymm0, ymm0, [rdi]
    vaddpd  ymm3, ymm3, ymm0
    add     rsi, 32
    add     rdi, 32
    sub     r11, 4
    jnz     .Lp4_vec
.Lp4_t2:
    mov     rax, r12
    and     rax, 3
.Lp4_t2loop:
    cmp     rax, 2
    jb      .Lp4_t1
    vmovupd xmm0, [rsi]
    vmulpd  xmm0, xmm0, [rdi]
    vaddpd  xmm4, xmm4, xmm0
    add     rsi, 16
    add     rdi, 16
    sub     rax, 2
    jnz     .Lp4_t2loop
.Lp4_t1:
    test    rax, rax
    jz      .Lp4_reduce
    vmovsd  xmm0, [rsi]
    mulsd   xmm0, [rdi]
    addsd   xmm4, xmm0
.Lp4_reduce:
    vextractf128 xmm1, ymm3, 1          # high 2 lanes
    vaddpd  xmm0, xmm3, xmm1            # pairwise sums (low 128 of ymm3)
    vhaddpd xmm1, xmm0, xmm0            # lane 0 = sum of all 4 lanes
    addsd   xmm1, xmm4                  # fold scalar tail
    movsd   xmm0, [rsp+0]               # alpha
    mulsd   xmm0, xmm1                  # alpha * dot
    addsd   xmm0, [r15]                 # + w[i]
    vmovsd  [r15], xmm0
    add     r15, 8                      # w -> next element
    dec     rcx
    jnz     .Lp4_row                    # rsi already at next row base

# =====================================================================
# Epilogue
# =====================================================================
    add     rsp, 88
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size   gemver, .-gemver
