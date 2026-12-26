# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64, GNU as, AT&T syntax. Uses AVX/AVX2 (no FMA3, no AVX-512).
# A, x, w are updated in place in the required phase order.

    .text
    .globl  gemver
    .type   gemver, @function

# Entry args: %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A,
#             %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2,
#             16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z
#
# Stack locals (rsp-relative after prologue):
#    0(%rsp) alpha   8(%rsp) beta  16(%rsp) u1   24(%rsp) v1
#   32(%rsp) u2     40(%rsp) v2   48(%rsp) y    56(%rsp) z
#   64(%rsp) w      72(%rsp) x
#
# Callee-saved state for the whole function:
#   %rbx = A base, %r12 = n, %r13 = 8*n (row stride in bytes),
#   %r14 = x base, %r15 = w base

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp                   # keeps %rsp 16-byte aligned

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
    movq    16(%rbp), %r15              # w base
    movq    24(%rbp), %r14              # x base
    movq    %rsi, %rbx                  # A base
    movq    %rdi, %r12                  # n
    mov     %rdi, %r13
    shl     $3, %r13                    # r13 = 8*n (row stride, bytes)

# =====================================================================
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (row-wise)
# =====================================================================
    xor     %ecx, %ecx                  # i = 0
.Lp1_row:
    mov     %rcx, %rax
    imul    %r13, %rax                  # rax = i*8*n (byte offset of row i)
    lea     (%rbx,%rax), %rsi           # &A[i][0]
    mov     16(%rsp), %rdx              # u1 base
    mov     32(%rsp), %r9               # u2 base
    mov     24(%rsp), %r10              # v1 base
    mov     40(%rsp), %rdi              # v2 base
    vbroadcastsd (%rdx,%rcx,8), %ymm2   # u1[i] in all lanes (elem i at 8*i)
    vbroadcastsd (%r9,%rcx,8), %ymm3    # u2[i] in all lanes (elem i at 8*i)
    mov     %r12, %r11
    and     $-4, %r11                   # full = n & ~3 (elements)
    lea     (%rsi,%r11,8), %r8          # end of vector part of this row
.Lp1_vec:
    cmp     %r8, %rsi
    jae     .Lp1_tail
    vmovupd (%rsi), %ymm0
    vmulpd  (%r10), %ymm2, %ymm4        # u1[i]*v1[j..]
    vmulpd  (%rdi), %ymm3, %ymm5        # u2[i]*v2[j..]
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %r10
    add     $32, %rdi
    jmp     .Lp1_vec
.Lp1_tail:
    mov     %r12, %r11
    and     $3, %r11                    # n & 3 remaining elements
.Lp1_s:
    test    %r11, %r11
    jz      .Lp1_adv
    vmovsd  (%rsi), %xmm0
    vmovsd  (%r10), %xmm1
    mulsd   %xmm2, %xmm1                # u1[i]*v1[j] (xmm2 lane0 = u1[i])
    vmovsd  (%rdi), %xmm5
    mulsd   %xmm3, %xmm5                # u2[i]*v2[j]
    addsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %r10
    add     $8, %rdi
    dec     %r11
    jnz     .Lp1_s
.Lp1_adv:
    inc     %rcx
    cmp     %r12, %rcx
    jne     .Lp1_row

# =====================================================================
# Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
#   Transpose-free form: for each j, add (beta*y[j]) * row_j(A) into x.
# =====================================================================
    xor     %ecx, %ecx                  # j = 0
.Lp2_row:
    mov     %rcx, %rax
    imul    %r13, %rax                  # rax = j*8*n (byte offset of row j)
    lea     (%rbx,%rax), %rsi           # &A[j][0]
    mov     48(%rsp), %rdx              # y base
    movsd   (%rdx,%rcx,8), %xmm2        # y[j] (element j at 8*j)
    movsd   8(%rsp), %xmm1              # beta
    mulsd   %xmm1, %xmm2                # scale = beta*y[j]
    vbroadcastsd %xmm2, %ymm2
    mov     %r12, %r11
    and     $-4, %r11
    mov     %r14, %rdi                  # x base (reset every j)
    lea     (%rdi,%r11,8), %r8
.Lp2_vec:
    cmp     %r8, %rdi
    jae     .Lp2_tail
    vmovupd (%rdi), %ymm0
    vmulpd  (%rsi), %ymm2, %ymm1        # scale * A[j][i..]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    jmp     .Lp2_vec
.Lp2_tail:
    mov     %r12, %r11
    and     $3, %r11
.Lp2_s:
    test    %r11, %r11
    jz      .Lp2_adv
    vmovsd  (%rsi), %xmm0
    mulsd   %xmm2, %xmm0                # A[j][i] * (beta*y[j])
    addsd   (%rdi), %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %r11
    jnz     .Lp2_s
.Lp2_adv:
    inc     %rcx
    cmp     %r12, %rcx
    jne     .Lp2_row

# =====================================================================
# Phase 3: x[i] += z[i]
# =====================================================================
    mov     %r12, %r11
    and     $-4, %r11
    mov     %r14, %rsi                  # x
    mov     56(%rsp), %rdx              # z
    lea     (%rsi,%r11,8), %r8
.Lp3_vec:
    cmp     %r8, %rsi
    jae     .Lp3_tail
    vmovupd (%rsi), %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdx
    jmp     .Lp3_vec
.Lp3_tail:
    mov     %r12, %r11
    and     $3, %r11
.Lp3_s:
    test    %r11, %r11
    jz      .Lp3_done
    movsd   (%rsi), %xmm0
    addsd   (%rdx), %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r11
    jnz     .Lp3_s
.Lp3_done:

# =====================================================================
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
# =====================================================================
    xor     %ecx, %ecx                  # i = 0
.Lp4_row:
    mov     %rcx, %rax
    imul    %r13, %rax
    lea     (%rbx,%rax), %rsi           # &A[i][0]
    mov     %r14, %rdi                  # x base (reset every row)
    mov     %r12, %r11
    and     $-4, %r11
    lea     (%rdi,%r11,8), %r8
    vxorpd  %ymm3, %ymm3, %ymm3         # 4-wide accumulator (fresh)
    vxorpd  %xmm4, %xmm4, %xmm4         # scalar-tail accumulator (fresh)
.Lp4_vec:
    cmp     %r8, %rdi
    jae     .Lp4_tail
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdi), %ymm0, %ymm0        # A[i][j..] * x[j..]
    vaddpd  %ymm0, %ymm3, %ymm3
    add     $32, %rsi
    add     $32, %rdi
    jmp     .Lp4_vec
.Lp4_tail:
    mov     %r12, %r11
    and     $3, %r11
.Lp4_s:
    test    %r11, %r11
    jz      .Lp4_reduce
    vmovsd  (%rsi), %xmm0
    mulsd   (%rdi), %xmm0
    addsd   %xmm0, %xmm4
    add     $8, %rsi
    add     $8, %rdi
    dec     %r11
    jnz     .Lp4_s
.Lp4_reduce:
    vextractf128 $1, %ymm3, %xmm1       # lanes 2,3
    vaddpd  %xmm3, %xmm1, %xmm1         # [p0+p2, p1+p3]
    vhaddpd %xmm1, %xmm1, %xmm1         # lane 0 = total of 4 lanes
    addsd   %xmm4, %xmm1                # fold scalar tail
    movsd   (%rsp), %xmm0               # alpha
    mulsd   %xmm0, %xmm1                # alpha * dot
    addsd   (%r15), %xmm1               # + w[i]
    vmovsd  %xmm1, (%r15)
    add     $8, %r15                    # w -> next element
    inc     %rcx
    cmp     %r12, %rcx
    jne     .Lp4_row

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
