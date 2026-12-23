    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64:
#   rdi = n,   xmm0 = alpha, xmm1 = beta
#   rsi = A,   rdx  = u1,    rcx   = v1
#   r8  = u2,  r9   = v2
#   stack args (at entry): w = 8(%rsp), x = 16(%rsp),
#                          y = 24(%rsp), z = 32(%rsp)

gemver:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # After 5 pushes, stack args are 40 bytes farther away.
    mov     48(%rsp), %rbx              # rbx = w
    mov     56(%rsp), %r12              # r12 = x
    mov     64(%rsp), %r13              # r13 = y
    mov     72(%rsp), %r14              # r14 = z

    # Broadcast alpha and beta into all lanes of ymm15 / ymm14.
    sub     $16, %rsp
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm15         # alpha
    vbroadcastsd 8(%rsp), %ymm14        # beta

    # ---------------- Phase 1 ----------------
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     %r15, %r15                  # i = 0
.Lp1_outer:
    cmp     %rdi, %r15
    jge     .Lp1_done
    mov     %r15, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r11         # r11 = &A[i*n]
    vbroadcastsd (%rdx,%r15,8), %ymm0   # u1[i]
    vbroadcastsd (%r8,%r15,8), %ymm1    # u2[i]
    xor     %r10, %r10                  # j = 0
.Lp1_vec:
    lea     4(%r10), %rax
    cmp     %rdi, %rax
    jg      .Lp1_tail                   # fewer than 4 columns left
    vmovupd (%rcx,%r10,8), %ymm2
    vmovupd (%r9,%r10,8), %ymm3
    vmovupd (%r11,%r10,8), %ymm4
    vmulpd  %ymm2, %ymm0, %ymm2         # u1[i] * v1[j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm3         # u2[i] * v2[j..j+3]
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r10,8)
    add     $4, %r10
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     %rdi, %r10
    jge     .Lp1_next
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r9,%r10,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r11,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r10,8)
    inc     %r10
    jmp     .Lp1_tail
.Lp1_next:
    inc     %r15
    jmp     .Lp1_outer
.Lp1_done:

    # ---------------- Phase 2 ----------------
    # x[i] += beta * A[j*n+i] * y[j]
    # Loops interchanged (j outer, i inner) for unit-stride access;
    # each x[i] still accumulates its j-terms in ascending order.
    xor     %r15, %r15                  # j = 0
.Lp2_outer:
    cmp     %rdi, %r15
    jge     .Lp2_done
    mov     %r15, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r11         # r11 = &A[j*n]
    vbroadcastsd (%r13,%r15,8), %ymm0   # y[j]
    vmulpd  %ymm14, %ymm0, %ymm0        # beta * y[j]
    xor     %r10, %r10                  # i = 0
.Lp2_vec:
    lea     4(%r10), %rax
    cmp     %rdi, %rax
    jg      .Lp2_tail
    vmovupd (%r11,%r10,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  (%r12,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%r10,8)
    add     $4, %r10
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %rdi, %r10
    jge     .Lp2_next
    vmovsd  (%r11,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r12,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r10,8)
    inc     %r10
    jmp     .Lp2_tail
.Lp2_next:
    inc     %r15
    jmp     .Lp2_outer
.Lp2_done:

    # ---------------- Phase 3 ----------------
    # x[i] += z[i]
    xor     %r10, %r10
.Lp3_vec:
    lea     4(%r10), %rax
    cmp     %rdi, %rax
    jg      .Lp3_tail
    vmovupd (%r12,%r10,8), %ymm0
    vaddpd  (%r14,%r10,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r10,8)
    add     $4, %r10
    jmp     .Lp3_vec
.Lp3_tail:
    cmp     %rdi, %r10
    jge     .Lp3_done
    vmovsd  (%r12,%r10,8), %xmm0
    vaddsd  (%r14,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r10,8)
    inc     %r10
    jmp     .Lp3_tail
.Lp3_done:

    # ---------------- Phase 4 ----------------
    # w[i] += alpha * sum_j A[i*n+j] * x[j]
    xor     %r15, %r15                  # i = 0
.Lp4_outer:
    cmp     %rdi, %r15
    jge     .Lp4_done
    mov     %r15, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r11         # r11 = &A[i*n]
    vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane accumulator
    xor     %r10, %r10                  # j = 0
.Lp4_vec:
    lea     4(%r10), %rax
    cmp     %rdi, %rax
    jg      .Lp4_hsum
    vmovupd (%r11,%r10,8), %ymm1
    vmulpd  (%r12,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    jmp     .Lp4_vec
.Lp4_hsum:
    # Reduce ymm0 to a scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lp4_tail:
    cmp     %rdi, %r10
    jge     .Lp4_store
    vmovsd  (%r11,%r10,8), %xmm1
    vmulsd  (%r12,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    jmp     .Lp4_tail
.Lp4_store:
    vmulsd  %xmm15, %xmm0, %xmm0        # alpha * sum
    vaddsd  (%rbx,%r15,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r15,8)
    inc     %r15
    jmp     .Lp4_outer
.Lp4_done:

    add     $16, %rsp
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
