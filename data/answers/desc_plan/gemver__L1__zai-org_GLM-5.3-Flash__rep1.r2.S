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
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1, %rcx = v1,
#   %r8 = u2, %r9 = v2, 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

# Stack locals (rsp-relative after prologue):
#    0(%rsp)  alpha     8(%rsp)  beta
#   16(%rsp)  u1       24(%rsp)  v1
#   32(%rsp)  u2       40(%rsp)  v2
#   48(%rsp)  y        56(%rsp)  z
#   64(%rsp)  w        72(%rsp)  x

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp                   # rsp stays 16-byte aligned

    # ---- stash arguments ----
    movsd   %xmm0, (%rsp)               # alpha
    movsd   %xmm1, 8(%rsp)              # beta
    movq    %rdx, 16(%rsp)              # u1
    movq    %rcx, 24(%rsp)              # v1
    movq    %r8, 32(%rsp)               # u2
    movq    %r9, 40(%rsp)               # v2
    movq    32(%rbp), %rax
    movq    %rax, 48(%rsp)              # y
    movq    40(%rbp), %rax
    movq    %rax, 56(%rsp)              # z
    movq    16(%rbp), %r15              # w  (persistent, +8 per row)
    movq    24(%rbp), %rax              # x  (persistent base)
    movq    %rax, 72(%rsp)
    movq    %rax, %r14
    movq    %rsi, %rbx                  # A  (persistent base)
    movq    %rdi, %r12                  # n  (persistent)
    mov     %rdi, %r13
    shl     $3, %r13                    # r13 = n*8 = row stride in bytes

# =====================================================================
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (row-wise, vectorized)
# =====================================================================
    mov     %r12, %rcx                  # row counter i = n
    mov     16(%rsp), %rdx              # u1 ptr
    mov     32(%rsp), %r9               # u2 ptr
    mov     %rbx, %rsi                  # current A row base
.Lp1_row:
    vbroadcastsd    (%rdx), %ymm2       # u1[i] in all lanes
    vbroadcastsd    (%r9), %ymm3        # u2[i] in all lanes
    mov     24(%rsp), %r10              # v1 base (fresh per row)
    mov     40(%rsp), %rdi              # v2 base (fresh per row)
    mov     %r12, %r11
    and     $-4, %r11                   # full = n & ~3
    test    %r11, %r11
    jz      .Lp1_t2
.Lp1_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  (%r10), %ymm2, %ymm4
    vmulpd  (%rdi), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %r10
    add     $32, %rdi
    sub     $4, %r11
    jnz     .Lp1_vec
.Lp1_t2:
    mov     %r12, %rax
    and     $3, %rax
.Lp1_t2loop:
    cmp     $2, %rax
    jb      .Lp1_t1
    vmovupd (%rsi), %xmm0
    vmulpd  (%r10), %xmm2, %xmm1
    vmulpd  (%rdi), %xmm3, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    add     $16, %rsi
    add     $16, %r10
    add     $16, %rdi
    sub     $2, %rax
    jnz     .Lp1_t2loop
.Lp1_t1:
    test    %rax, %rax
    jz      .Lp1_adv
    vmovsd  (%rsi), %xmm0
    vmovsd  (%r10), %xmm1
    mulsd   %xmm2, %xmm1
    vmovsd  (%rdi), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi                    # rsi is carried into the next row
.Lp1_adv:
    add     $8, %rdx                    # u1 -> next element
    add     $8, %r9                     # u2 -> next element
    dec     %rcx
    jnz     .Lp1_row                    # rsi already at next row base

# =====================================================================
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Transpose-free form: for each j, add (beta*y[j]) * row_j(A) into x.
# =====================================================================
    mov     %r12, %rcx                  # j counter = n
    mov     %rbx, %rsi                  # current A row base
    mov     48(%rsp), %rdx              # y ptr
.Lp2_row:
    movsd   (%rdx), %xmm2               # y[j]
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm2                # scale = beta*y[j]
    vbroadcastsd    %xmm2, %ymm2        # broadcast scale (AVX2 reg form)
    mov     %r14, %rdi                  # x ptr (reset per row j)
    mov     %r12, %r11
    and     $-4, %r11
    test    %r11, %r11
    jz      .Lp2_t2
.Lp2_vec:
    vmovupd (%rdi), %ymm0
    vmulpd  (%rsi), %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %r11
    jnz     .Lp2_vec
.Lp2_t2:
    mov     %r12, %rax
    and     $3, %rax
.Lp2_t2loop:
    cmp     $2, %rax
    jb      .Lp2_t1
    vmovupd (%rdi), %xmm0
    vmulpd  (%rsi), %xmm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)
    add     $16, %rdi
    add     $16, %rsi
    sub     $2, %rax
    jnz     .Lp2_t2loop
.Lp2_t1:
    test    %rax, %rax
    jz      .Lp2_adv
    vmovsd  (%rsi), %xmm0
    mulsd   %xmm2, %xmm0                # A[j][i] * (beta*y[j])
    addsd   (%rdi), %xmm0               # + x[i]
    vmovsd  %xmm0, (%rdi)
    add     $8, %rsi                    # rsi is carried into the next row
.Lp2_adv:
    add     $8, %rdx                    # y -> next element
    dec     %rcx
    jnz     .Lp2_row                    # rsi already at next row base

# =====================================================================
# Phase 3: x[i] += z[i]
# =====================================================================
    mov     %r14, %rsi                  # x
    mov     56(%rsp), %rdx              # z
    mov     %r12, %r11
    and     $-4, %r11
    test    %r11, %r11
    jz      .Lp3_t2
.Lp3_vec:
    vmovupd (%rsi), %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %r11
    jnz     .Lp3_vec
.Lp3_t2:
    mov     %r12, %rax
    and     $3, %rax
.Lp3_t2loop:
    cmp     $2, %rax
    jb      .Lp3_t1
    vmovupd (%rsi), %xmm0
    vaddpd  (%rdx), %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rax
    jnz     .Lp3_t2loop
.Lp3_t1:
    test    %rax, %rax
    jz      .Lp3_done
    movsd   (%rsi), %xmm0
    addsd   (%rdx), %xmm0
    vmovsd  %xmm0, (%rsi)
.Lp3_done:

# =====================================================================
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
# =====================================================================
    mov     %r12, %rcx                  # row counter i = n
    mov     %rbx, %rsi                  # current A row base
.Lp4_row:
    vxorpd  %ymm3, %ymm3, %ymm3         # 4-wide accumulator (fresh)
    vxorpd  %xmm4, %xmm4, %xmm4         # scalar-tail accumulator (fresh)
    mov     %r14, %rdi                  # x ptr (reset per row)
    mov     %r12, %r11
    and     $-4, %r11
    test    %r11, %r11
    jz      .Lp4_t2
.Lp4_vec:
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdi), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %r11
    jnz     .Lp4_vec
.Lp4_t2:
    mov     %r12, %rax
    and     $3, %rax
.Lp4_t2loop:
    cmp     $2, %rax
    jb      .Lp4_t1
    vmovupd (%rsi), %xmm0
    vmulpd  (%rdi), %xmm0, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    add     $16, %rsi
    add     $16, %rdi
    sub     $2, %rax
    jnz     .Lp4_t2loop
.Lp4_t1:
    test    %rax, %rax
    jz      .Lp4_reduce
    vmovsd  (%rsi), %xmm0
    mulsd   (%rdi), %xmm0
    addsd   %xmm0, %xmm4
    add     $8, %rsi                    # rsi is carried into the next row
.Lp4_reduce:
    vextractf128    $1, %ymm3, %xmm1    # high 2 lanes
    vaddpd  %xmm1, %xmm3, %xmm0         # pairwise lane sums
    vhaddpd %xmm0, %xmm0, %xmm1         # lane 0 = sum of all 4 lanes
    addsd   %xmm4, %xmm1                # fold scalar tail
    movsd   (%rsp), %xmm0               # alpha
    mulsd   %xmm1, %xmm0                # alpha * dot
    addsd   (%r15), %xmm0               # + w[i]
    vmovsd  %xmm0, (%r15)
    add     $8, %r15                    # w -> next element
    dec     %rcx
    jnz     .Lp4_row                    # rsi already at next row base

# =====================================================================
# Epilogue
# =====================================================================
    add     $88, %rsp
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemver, .-gemver
