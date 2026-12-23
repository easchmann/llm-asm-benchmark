# ---------------------------------------------------------------------------
# gemver (double precision)
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes (row-major A, element (i,j) at A[i*n+j]):
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * A[j][i] * y[j]     (i/j loops exchanged: bit-exact
#                                            for every x[i], because each
#                                            x[i] still accumulates over
#                                            j = 0..n-1 in ascending order)
#   3) x[i]    += z[i]
#   4) w[i]    += alpha * A[i][j] * x[j]
#
# System V AMD64: n->rdi, alpha->xmm0, beta->xmm1, A->rsi, u1->rdx,
#                 v1->rcx, u2->r8, v2->r9, stack args: w=+16, x=+24,
#                 y=+32, z=+40 (rbp-relative).
#
# Uses only AVX (256-bit) instructions. No AVX-512, no calls.
# ---------------------------------------------------------------------------

        .text
        .globl  gemver
        .type   gemver, @function
        .align  16

gemver:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $40, %rsp               # scratch slots: alpha @ 0(%rsp), beta @ 8(%rsp)

        vmovsd  %xmm0, (%rsp)           # save alpha for later broadcast
        vmovsd  %xmm1, 8(%rsp)          # save beta  for later broadcast

        mov     %rdi, %r12
        and     $-4, %r12               # r12 = n & ~3   (4-wide vector limit)
        mov     %rdi, %r13
        and     $-8, %r13               # r13 = n & ~7   (8-wide vector limit, phase 4)

# ------------------- phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------
        xorl    %r10d, %r10d            # i = 0
.Lp1_row:
        cmp     %rdi, %r10
        jae     .Lp1_done
        vbroadcastsd (%rdx,%r10,8), %ymm8       # u1[i]
        vbroadcastsd (%r8,%r10,8),  %ymm9       # u2[i]
        mov     %r10, %rax
        imul    %rdi, %rax
        lea     (%rsi,%rax,8), %r14             # r14 = &A[i*n]
        xorl    %r11d, %r11d                    # j = 0
.Lp1_vec:
        cmp     %r12, %r11
        jae     .Lp1_tail
        vmulpd  (%rcx,%r11,8), %ymm8, %ymm0     # u1[i]*v1[j..j+3]
        vaddpd  (%r14,%r11,8), %ymm0, %ymm0     # + A[i][j..j+3]
        vmulpd  (%r9,%r11,8),  %ymm9, %ymm1     # u2[i]*v2[j..j+3]
        vaddpd  %ymm1, %ymm0, %ymm0             # (A + u1v1) + u2v2  (C order)
        vmovupd %ymm0, (%r14,%r11,8)
        add     $4, %r11
        jmp     .Lp1_vec
.Lp1_tail:
        cmp     %rdi, %r11
        jae     .Lp1_next
.Lp1_tbody:
        vmulsd  (%rcx,%r11,8), %xmm8, %xmm0
        vaddsd  (%r14,%r11,8), %xmm0, %xmm0
        vmulsd  (%r9,%r11,8),  %xmm9, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%r11,8)
        inc     %r11
        cmp     %rdi, %r11
        jb      .Lp1_tbody
.Lp1_next:
        inc     %r10
        jmp     .Lp1_row
.Lp1_done:

# ---------------- phase 2: x[i] += beta * A[j][i] * y[j] --------------------
        mov     24(%rbp), %rbx          # rbx = x (kept through phases 2-4)
        mov     32(%rbp), %rax          # rax = y
        vbroadcastsd 8(%rsp), %ymm15    # beta
        xorl    %r10d, %r10d            # j = 0
.Lp2_row:
        cmp     %rdi, %r10
        jae     .Lp2_done
        vbroadcastsd (%rax,%r10,8), %ymm2       # y[j]
        mov     %r10, %rdx
        imul    %rdi, %rdx
        lea     (%rsi,%rdx,8), %r14             # r14 = &A[j*n]
        xorl    %r11d, %r11d                    # i = 0
.Lp2_vec:
        cmp     %r12, %r11
        jae     .Lp2_tail
        vmulpd  (%r14,%r11,8), %ymm15, %ymm0    # beta*A[j][i..i+3]
        vmulpd  %ymm2, %ymm0, %ymm0             # * y[j]
        vaddpd  (%rbx,%r11,8), %ymm0, %ymm0     # + x[i..i+3]
        vmovupd %ymm0, (%rbx,%r11,8)
        add     $4, %r11
        jmp     .Lp2_vec
.Lp2_tail:
        cmp     %rdi, %r11
        jae     .Lp2_next
.Lp2_tbody:
        vmulsd  (%r14,%r11,8), %xmm15, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vaddsd  (%rbx,%r11,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%r11,8)
        inc     %r11
        cmp     %rdi, %r11
        jb      .Lp2_tbody
.Lp2_next:
        inc     %r10
        jmp     .Lp2_row
.Lp2_done:

# ------------------------- phase 3: x[i] += z[i] ----------------------------
        mov     40(%rbp), %rax          # rax = z
        xorl    %r10d, %r10d
.Lp3_vec:
        cmp     %r12, %r10
        jae     .Lp3_tail
        vmovupd (%rbx,%r10,8), %ymm0
        vaddpd  (%rax,%r10,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%r10,8)
        add     $4, %r10
        jmp     .Lp3_vec
.Lp3_tail:
        cmp     %rdi, %r10
        jae     .Lp4_prep
.Lp3_tbody:
        vmovsd  (%rbx,%r10,8), %xmm0
        vaddsd  (%rax,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%r10,8)
        inc     %r10
        cmp     %rdi, %r10
        jb      .Lp3_tbody

# ---------------- phase 4: w[i] += alpha * sum_j A[i][j]*x[j] ---------------
.Lp4_prep:
        mov     16(%rbp), %rax          # rax = w
        vbroadcastsd (%rsp), %ymm14     # alpha
        xorl    %r10d, %r10d            # i = 0
.Lp4_row:
        cmp     %rdi, %r10
        jae     .Lp4_done
        mov     %r10, %rdx
        imul    %rdi, %rdx
        lea     (%rsi,%rdx,8), %r14             # r14 = &A[i*n]
        vxorpd  %ymm3, %ymm3, %ymm3             # acc0 = 0
        vxorpd  %ymm5, %ymm5, %ymm5             # acc1 = 0
        xorl    %r11d, %r11d                    # j = 0
.Lp4_vec8:
        cmp     %r13, %r11
        jae     .Lp4_vec4
        vmulpd  (%r14,%r11,8), %ymm14, %ymm0    # alpha*A[i][j..j+3]
        vmulpd  (%rbx,%r11,8), %ymm0,  %ymm0    # * x[j..j+3]
        vaddpd  %ymm0, %ymm3, %ymm3
        vmulpd  32(%r14,%r11,8), %ymm14, %ymm1  # next 4 elements
        vmulpd  32(%rbx,%r11,8), %ymm1,  %ymm1
        vaddpd  %ymm1, %ymm5, %ymm5
        add     $8, %r11
        jmp     .Lp4_vec8
.Lp4_vec4:
        cmp     %r12, %r11
        jae     .Lp4_reduce
        vmulpd  (%r14,%r11,8), %ymm14, %ymm0
        vmulpd  (%rbx,%r11,8), %ymm0,  %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        add     $4, %r11
        jmp     .Lp4_vec4
.Lp4_reduce:
        vextractf128 $1, %ymm3, %xmm0           # horizontal sum acc0
        vaddpd   %xmm3, %xmm0, %xmm0            # [p0+p2, p1+p3]
        vpermilpd $1, %xmm0, %xmm1              # [p1+p3, p0+p2]
        vaddsd   %xmm1, %xmm0, %xmm4            # s0
        vextractf128 $1, %ymm5, %xmm0           # horizontal sum acc1
        vaddpd   %xmm5, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm6            # s1
        vaddsd   %xmm6, %xmm4, %xmm4            # total = s0 + s1
.Lp4_tail:
        cmp     %rdi, %r11
        jae     .Lp4_store
.Lp4_tbody:
        vmulsd  (%r14,%r11,8), %xmm14, %xmm0    # alpha*A[i][j]
        vmulsd  (%rbx,%r11,8), %xmm0,  %xmm0    # * x[j]
        vaddsd  %xmm0, %xmm4, %xmm4
        inc     %r11
        cmp     %rdi, %r11
        jb      .Lp4_tbody
.Lp4_store:
        vaddsd  (%rax,%r10,8), %xmm4, %xmm4     # total + w[i]
        vmovsd  %xmm4, (%rax,%r10,8)
        inc     %r10
        jmp     .Lp4_row
.Lp4_done:
        vzeroupper
        add     $40, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
