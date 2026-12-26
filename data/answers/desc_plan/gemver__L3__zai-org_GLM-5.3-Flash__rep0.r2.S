# gemver — x86-64, GNU assembler, AT&T syntax, System V AMD64 ABI.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[i] += beta * (A^T y)[i]; then x[i] += z[i]
# Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
#
# Only VEX-encoded AVX/AVX2 instructions are used (no AVX-512, no FMA).
# All vector accesses are unaligned (vmovupd); tails are scalar (vmovsd).
#
# NOTE: VEX.128 instructions zero the upper 128 bits of the destination
# YMM register.  The Phase 3 scalar tail therefore accumulates into a
# SEPARATE register (xmm5) instead of the vector accumulator (ymm1),
# otherwise each tail iteration would wipe the s2/s3 partial sums.

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    # Args on arrival:
    #   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
    #   rdx = u1, rcx = v1, r8 = u2, r9 = v2,
    #   [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
    push    %rbx
    push    %rbp
    sub     $64, %rsp
    # Stack args now at [rsp+88] (w), [rsp+96] (x), [rsp+104] (y), [rsp+112] (z)

    # ---- Local frame ----
    # [rsp+0]  w      [rsp+8]  x      [rsp+16] y      [rsp+24] z
    # [rsp+32] alpha  [rsp+40] beta   [rsp+48] n      [rsp+56] A
    mov     %rsi, 56(%rsp)                  # save A pointer
    mov     88(%rsp), %rax
    mov     %rax, 0(%rsp)                   # w
    mov     96(%rsp), %rax
    mov     %rax, 8(%rsp)                   # x
    mov     104(%rsp), %rax
    mov     %rax, 16(%rsp)                  # y
    mov     112(%rsp), %rax
    mov     %rax, 24(%rsp)                  # z
    vmovsd  %xmm0, 32(%rsp)                 # alpha
    vmovsd  %xmm1, 40(%rsp)                 # beta
    mov     %rdi, 48(%rsp)                  # n

    mov     48(%rsp), %rbp
    shl     $3, %rbp                        # rbp = n*8 = row stride in bytes

# ============================================================
# PHASE 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ============================================================
    mov     %rsi, %rdi                      # rdi = A row cursor
    mov     %rcx, %r10                      # r10 = v1 base
    mov     %r9,  %r11                      # r11 = v2 base
    mov     %r8,  %rsi                      # rsi = u2 cursor (rdx = u1 cursor)
    mov     48(%rsp), %rbx                  # rbx = row counter = n
    mov     %rbp, %r8
    and     $-32, %r8                       # r8 = vectorizable prefix bytes
.L1_row:
    vbroadcastsd (%rdx), %ymm0             # ymm0 = u1[i]
    vbroadcastsd (%rsi), %ymm1             # ymm1 = u2[i]
    xor     %eax, %eax
.L1_vec:
    cmp     %r8, %rax
    jae     .L1_tail
    vmovupd (%rdi,%rax), %ymm2             # A row chunk
    vmovupd (%r10,%rax), %ymm3             # v1 chunk
    vmulpd  %ymm0, %ymm3, %ymm3            # u1[i]*v1[j]
    vmovupd (%r11,%rax), %ymm4             # v2 chunk
    vmulpd  %ymm1, %ymm4, %ymm4            # u2[i]*v2[j]
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax)
    add     $32, %rax
    jmp     .L1_vec
.L1_tail:
    cmp     %rbp, %rax
    jae     .L1_next
    vmovsd  (%rdi,%rax), %xmm2
    vmovsd  (%r10,%rax), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3            # u1[i]*v1[j] (low lane)
    vmovsd  (%r11,%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4            # u2[i]*v2[j] (low lane)
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax)
    add     $8, %rax
    jmp     .L1_tail
.L1_next:
    add     %rbp, %rdi
    add     $8, %rdx
    add     $8, %rsi
    dec     %rbx
    jne     .L1_row

# ============================================================
# PHASE 2: x[i] += beta * (A^T y)[i]   (rank-1 updates over rows of A)
#          then   x[i] += z[i]
# ============================================================
    vbroadcastsd 40(%rsp), %ymm15           # ymm15 = beta
    mov     48(%rsp), %rbx                  # row counter = n
    mov     56(%rsp), %rdi                  # rdi = A row cursor
    mov     16(%rsp), %rsi                  # rsi = y cursor
    mov     8(%rsp),  %r10                  # r10 = x base
    mov     %rbp, %r8
    and     $-32, %r8
.L2_row:
    vbroadcastsd (%rsi), %ymm1             # ymm1 = y[j]
    vmulpd  %ymm15, %ymm1, %ymm1           # ymm1 = beta*y[j] (lane0 usable in tail)
    xor     %eax, %eax
.L2_vec:
    cmp     %r8, %rax
    jae     .L2_tail
    vmovupd (%rdi,%rax), %ymm2             # A[j][i..i+3] (contiguous row of A)
    vmulpd  %ymm1, %ymm2, %ymm3            # beta*y[j]*A[j][i..i+3]
    vmovupd (%r10,%rax), %ymm4             # x[i..i+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rax)
    add     $32, %rax
    jmp     .L2_vec
.L2_tail:
    cmp     %rbp, %rax
    jae     .L2_next
    vmovsd  (%rdi,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2            # beta*y[j]*A[j][i]
    vmovsd  (%r10,%rax), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r10,%rax)
    add     $8, %rax
    jmp     .L2_tail
.L2_next:
    add     %rbp, %rdi
    add     $8, %rsi
    dec     %rbx
    jne     .L2_row

    # x[i] += z[i]
    mov     8(%rsp),  %r10                  # x base
    mov     24(%rsp), %r11                  # z base
    mov     %rbp, %r8
    and     $-32, %r8
    xor     %eax, %eax
.L2z_vec:
    cmp     %r8, %rax
    jae     .L2z_tail
    vmovupd (%r10,%rax), %ymm2
    vmovupd (%r11,%rax), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax)
    add     $32, %rax
    jmp     .L2z_vec
.L2z_tail:
    cmp     %rbp, %rax
    jae     .L2z_done
    vmovsd  (%r10,%rax), %xmm2
    vaddsd  (%r11,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax)
    add     $8, %rax
    jmp     .L2z_tail
.L2z_done:

# ============================================================
# PHASE 3: w[i] += alpha * sum_j A[i][j] * x[j]   (x = updated x)
# ============================================================
    vbroadcastsd 32(%rsp), %ymm15           # ymm15 = alpha
    mov     48(%rsp), %rbx                  # row counter = n
    mov     56(%rsp), %rdi                  # rdi = A row cursor
    mov     8(%rsp),  %r10                  # r10 = x base (read-only)
    mov     0(%rsp),  %r11                  # r11 = w cursor
    mov     %rbp, %r8
    and     $-32, %r8
.L3_row:
    vxorpd  %ymm1, %ymm1, %ymm1            # vector accumulator = 0
    vxorpd  %ymm5, %ymm5, %ymm5            # tail accumulator (lane 0 only) = 0
    xor     %eax, %eax
.L3_vec:
    cmp     %r8, %rax
    jae     .L3_tail
    vmovupd (%rdi,%rax), %ymm2             # A row chunk
    vmovupd (%r10,%rax), %ymm3             # x chunk
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rax
    jmp     .L3_vec
.L3_tail:
    cmp     %rbp, %rax
    jae     .L3_red
    vmovsd  (%rdi,%rax), %xmm2
    vmovsd  (%r10,%rax), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5            # accumulate into tail accumulator
    add     $8, %rax
    jmp     .L3_tail
.L3_red:
    # ymm1 lanes = s0,s1,s2,s3 (unused lanes are zero); xmm5 lane0 = tail sum
    vextractf128 $1, %ymm1, %xmm2           # xmm2 = (s2, s3)
    vaddpd   %xmm1, %xmm2, %xmm2            # xmm2 = (s0+s2, s1+s3)
    vhaddpd  %xmm2, %xmm2, %xmm2            # lane0 = (s1+s3)+(s0+s2) = total
    vaddsd   %xmm5, %xmm2, %xmm2            # add the tail sum
    vmulsd   %xmm15, %xmm2, %xmm2           # * alpha
    vaddsd   (%r11), %xmm2, %xmm2           # + w[i]
    vmovsd   %xmm2, (%r11)                  # w[i] = result
    add     $8, %r11
    add     %rbp, %rdi
    dec     %rbx
    jne     .L3_row

    vzeroupper
    add     $64, %rsp
    pop     %rbp
    pop     %rbx
    ret

    .size   gemver, .-gemver
