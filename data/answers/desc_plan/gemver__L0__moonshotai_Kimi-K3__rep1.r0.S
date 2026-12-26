# gemver.S -- x86-64 (System V AMD64), GNU as, AT&T syntax
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Entry state:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
#   xmm0 = alpha, xmm1 = beta
#
# After pushing rbx/r12/r13 (24 bytes) the stack args sit at
#   [rsp+32]=w, [rsp+40]=x, [rsp+48]=y, [rsp+56]=z.
#
# Persistent registers:
#   rbx = A base, r12 = n, r13 = n*8 (row stride in bytes),
#   rdi = n & ~3  (4-wide vector bound for phases 1-3 and phase-4 cleanup),
#   r11 = n & ~15 (phase-4 16-wide main bound),
#   ymm14 = alpha broadcast in 4 lanes, ymm15 = beta broadcast in 4 lanes.

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %rbx              # rbx = A
    mov     %r12, %r13
    shl     $3, %r13                # r13 = n*8
    mov     %r12, %rdi
    and     $-4, %rdi               # rdi = n & ~3
    vbroadcastsd %xmm0, %ymm14      # alpha in all lanes
    vbroadcastsd %xmm1, %ymm15      # beta  in all lanes

# ----------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rax = i, r10 = &A[i][0], rsi = j
#   rdx = u1, rcx = v1, r8 = u2, r9 = v2
# ----------------------------------------------------------------------
    xor     %eax, %eax
    mov     %rbx, %r10
.L1_outer:
    cmp     %r12, %rax
    jge     .L1_done
    vbroadcastsd (%rdx,%rax,8), %ymm6   # u1[i] x4
    vbroadcastsd (%r8,%rax,8),  %ymm7   # u2[i] x4
    xor     %esi, %esi
.L1_vec:
    cmp     %rdi, %rsi
    jge     .L1_tail
    vmovupd (%rcx,%rsi,8), %ymm0        # v1[j..j+3]
    vmovupd (%r9,%rsi,8),  %ymm1        # v2[j..j+3]
    vmovupd (%r10,%rsi,8), %ymm2        # A[i][j..j+3]
    vmulpd  %ymm0, %ymm6, %ymm0         # u1[i]*v1
    vmulpd  %ymm1, %ymm7, %ymm1         # u2[i]*v2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    add     $4, %rsi
    jmp     .L1_vec
.L1_tail:
    cmp     %r12, %rsi
    jge     .L1_next
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmovsd  (%r9,%rsi,8),  %xmm1
    vmovsd  (%r10,%rsi,8), %xmm2
    vmulsd  %xmm0, %xmm6, %xmm0
    vmulsd  %xmm1, %xmm7, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rsi,8)
    inc     %rsi
    jmp     .L1_tail
.L1_next:
    inc     %rax
    add     %r13, %r10
    jmp     .L1_outer
.L1_done:

# ----------------------------------------------------------------------
# Phase 2: x[i] += beta * A[j][i] * y[j]
#   rax = j (outer), rsi = i (inner), r10 = &A[j][0]
#   r8 = x, r9 = y ; ymm7 = beta*y[j] broadcast
# ----------------------------------------------------------------------
    mov     40(%rsp), %r8             # x
    mov     48(%rsp), %r9             # y
    xor     %eax, %eax
    mov     %rbx, %r10
.L2_outer:
    cmp     %r12, %rax
    jge     .L2_done
    vbroadcastsd (%r9,%rax,8), %ymm7  # y[j] x4
    vmulpd  %ymm15, %ymm7, %ymm7      # beta*y[j] x4
    xor     %esi, %esi
.L2_vec:
    cmp     %rdi, %rsi
    jge     .L2_tail
    vmovupd (%r10,%rsi,8), %ymm0      # A[j][i..i+3]
    vmovupd (%r8,%rsi,8),  %ymm1      # x[i..i+3]
    vmulpd  %ymm0, %ymm7, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rsi,8)
    add     $4, %rsi
    jmp     .L2_vec
.L2_tail:
    cmp     %r12, %rsi
    jge     .L2_next
    vmovsd  (%r10,%rsi,8), %xmm0
    vmovsd  (%r8,%rsi,8),  %xmm1
    vmulsd  %xmm0, %xmm7, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rsi,8)
    inc     %rsi
    jmp     .L2_tail
.L2_next:
    inc     %rax
    add     %r13, %r10
    jmp     .L2_outer
.L2_done:

# ----------------------------------------------------------------------
# Phase 3: x[i] += z[i]
#   rdi = nv, r8 = x, r9 = z, rsi = i
# ----------------------------------------------------------------------
    mov     56(%rsp), %r9             # z
    xor     %esi, %esi
.L3_vec:
    cmp     %rdi, %rsi
    jge     .L3_tail
    vmovupd (%r8,%rsi,8), %ymm1
    vmovupd (%r9,%rsi,8), %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rsi,8)
    add     $4, %rsi
    jmp     .L3_vec
.L3_tail:
    cmp     %r12, %rsi
    jge     .L3_done
    vmovsd  (%r8,%rsi,8), %xmm1
    vmovsd  (%r9,%rsi,8), %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rsi,8)
    inc     %rsi
    jmp     .L3_tail
.L3_done:

# ----------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
#   rax = i, r10 = &A[i][0], rsi = j
#   r9 = w, r8 = x, r11 = n & ~15
#   ymm4-ymm7 = accumulators, xmm4 = scalar dot product
# ----------------------------------------------------------------------
    mov     32(%rsp), %r9             # w
    mov     %r12, %r11
    and     $-16, %r11                # r11 = n & ~15
    xor     %eax, %eax
    mov     %rbx, %r10
.L4_outer:
    cmp     %r12, %rax
    jge     .L4_done
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xor     %esi, %esi
.L4_main:                             # 16 doubles per iteration
    cmp     %r11, %rsi
    jge     .L4_fold
    vmovupd (%r10,%rsi,8),     %ymm0
    vmovupd (%r8,%rsi,8),      %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%r10,%rsi,8),   %ymm0
    vmovupd 32(%r8,%rsi,8),    %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5
    vmovupd 64(%r10,%rsi,8),   %ymm0
    vmovupd 64(%r8,%rsi,8),    %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    vmovupd 96(%r10,%rsi,8),   %ymm0
    vmovupd 96(%r8,%rsi,8),    %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm7, %ymm7
    add     $16, %rsi
    jmp     .L4_main
.L4_fold:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
.L4_vec4:                             # up to three 4-wide blocks
    cmp     %rdi, %rsi
    jge     .L4_hsum
    vmovupd (%r10,%rsi,8), %ymm0
    vmovupd (%r8,%rsi,8),  %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rsi
    jmp     .L4_vec4
.L4_hsum:                             # reduce ymm4 -> scalar in xmm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4       # lanes 0+2, 1+3
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
.L4_tail:                             # up to 3 scalar elements
    cmp     %r12, %rsi
    jge     .L4_fin
    vmovsd  (%r10,%rsi,8), %xmm0
    vmulsd  (%r8,%rsi,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    inc     %rsi
    jmp     .L4_tail
.L4_fin:
    vmulsd  %xmm14, %xmm4, %xmm4      # alpha * dot
    vmovsd  (%r9,%rax,8), %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%rax,8)
    inc     %rax
    add     %r13, %r10
    jmp     .L4_outer
.L4_done:

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
