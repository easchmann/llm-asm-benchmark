        .text
        .globl  gemver
        .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
# rdx = u1, rcx = v1, r8 = u2, r9 = v2
# stack: 16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z

gemver:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        test    %rdi, %rdi
        jle     .Lret

        mov     %rdi, %r14              # n
        mov     %rsi, %r15              # A
        mov     %rdx, -56(%rbp)         # u1
        mov     %rcx, -64(%rbp)         # v1
        mov     %r8,  -72(%rbp)         # u2
        mov     %r9,  -80(%rbp)         # v2
        vmovsd  %xmm0, -88(%rbp)        # alpha
        vmovsd  %xmm1, -96(%rbp)        # beta

        mov     %r14, %r13
        and     $-4, %r13               # n4 = n & ~3  (vector trip count)
        mov     %r13, -104(%rbp)

# ---------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------
        xor     %rbx, %rbx              # i
        mov     %r15, %r12              # row ptr

.Lp1_row:
        mov     -56(%rbp), %rax
        vbroadcastsd (%rax,%rbx,8), %ymm0       # u1[i]
        mov     -72(%rbp), %rax
        vbroadcastsd (%rax,%rbx,8), %ymm1       # u2[i]
        mov     -64(%rbp), %r9          # v1
        mov     -80(%rbp), %r10         # v2
        mov     -104(%rbp), %r13        # n4

        xor     %rcx, %rcx              # j
        test    %r13, %r13
        jz      .Lp1_tail

.Lp1_vec:
        vmovupd (%r9,%rcx,8), %ymm2
        vmovupd (%r10,%rcx,8), %ymm3
        vmovupd (%r12,%rcx,8), %ymm4
        vfmadd231pd %ymm0, %ymm2, %ymm4
        vfmadd231pd %ymm1, %ymm3, %ymm4
        vmovupd %ymm4, (%r12,%rcx,8)
        add     $4, %rcx
        cmp     %r13, %rcx
        jb      .Lp1_vec

.Lp1_tail:
        cmp     %r14, %rcx
        jae     .Lp1_next
.Lp1_t1:
        vmovsd  (%r9,%rcx,8), %xmm2
        vmovsd  (%r10,%rcx,8), %xmm3
        vmovsd  (%r12,%rcx,8), %xmm4
        vfmadd231sd %xmm0, %xmm2, %xmm4
        vfmadd231sd %xmm1, %xmm3, %xmm4
        vmovsd  %xmm4, (%r12,%rcx,8)
        add     $1, %rcx
        cmp     %r14, %rcx
        jb      .Lp1_t1

.Lp1_next:
        lea     (%r12,%r14,8), %r12     # next row
        add     $1, %rbx
        cmp     %r14, %rbx
        jb      .Lp1_row

# ---------------------------------------------------------------
# Phase 2: x = x + beta * A^T y + z
#   x[j] += beta * sum_i A[i][j]*y[i]  + z[j]
# Done as: first x[j] += z[j], then accumulate columns by rows
#   (row-wise AXPY: for each i, x[] += (beta*y[i]) * A[i][]).
# ---------------------------------------------------------------
        mov     24(%rbp), %r11          # x
        mov     40(%rbp), %rax          # z
        mov     -104(%rbp), %r13        # n4
        xor     %rcx, %rcx
        test    %r13, %r13
        jz      .Lp2a_tail
.Lp2a_vec:
        vmovupd (%r11,%rcx,8), %ymm0
        vaddpd  (%rax,%rcx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rcx,8)
        add     $4, %rcx
        cmp     %r13, %rcx
        jb      .Lp2a_vec
.Lp2a_tail:
        cmp     %r14, %rcx
        jae     .Lp2b
.Lp2a_t1:
        vmovsd  (%r11,%rcx,8), %xmm0
        vaddsd  (%rax,%rcx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rcx,8)
        add     $1, %rcx
        cmp     %r14, %rcx
        jb      .Lp2a_t1

.Lp2b:
        mov     32(%rbp), %r10          # y
        vbroadcastsd -96(%rbp), %ymm15  # beta (broadcast)
        xor     %rbx, %rbx              # i
        mov     %r15, %r12              # row ptr

.Lp2_row:
        vbroadcastsd (%r10,%rbx,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    # s = beta*y[i]
        mov     -104(%rbp), %r13
        xor     %rcx, %rcx
        test    %r13, %r13
        jz      .Lp2_tail
.Lp2_vec:
        vmovupd (%r12,%rcx,8), %ymm1
        vmovupd (%r11,%rcx,8), %ymm2
        vfmadd231pd %ymm0, %ymm1, %ymm2
        vmovupd %ymm2, (%r11,%rcx,8)
        add     $4, %rcx
        cmp     %r13, %rcx
        jb      .Lp2_vec
.Lp2_tail:
        cmp     %r14, %rcx
        jae     .Lp2_next
.Lp2_t1:
        vmovsd  (%r12,%rcx,8), %xmm1
        vmovsd  (%r11,%rcx,8), %xmm2
        vfmadd231sd %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, (%r11,%rcx,8)
        add     $1, %rcx
        cmp     %r14, %rcx
        jb      .Lp2_t1
.Lp2_next:
        lea     (%r12,%r14,8), %r12
        add     $1, %rbx
        cmp     %r14, %rbx
        jb      .Lp2_row

# ---------------------------------------------------------------
# Phase 3: w = w + alpha * A x
#   w[i] += alpha * sum_j A[i][j]*x[j]
# ---------------------------------------------------------------
        mov     16(%rbp), %r9           # w
        vmovsd  -88(%rbp), %xmm14       # alpha (scalar)
        xor     %rbx, %rbx              # i
        mov     %r15, %r12              # row ptr

.Lp3_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1
        mov     -104(%rbp), %r13
        xor     %rcx, %rcx

        # 8-wide unrolled portion
        mov     %r14, %rax
        and     $-8, %rax               # n8
        test    %rax, %rax
        jz      .Lp3_v4
.Lp3_v8:
        vmovupd (%r12,%rcx,8), %ymm2
        vmovupd 32(%r12,%rcx,8), %ymm3
        vmovupd (%r11,%rcx,8), %ymm4
        vmovupd 32(%r11,%rcx,8), %ymm5
        vfmadd231pd %ymm2, %ymm4, %ymm0
        vfmadd231pd %ymm3, %ymm5, %ymm1
        add     $8, %rcx
        cmp     %rax, %rcx
        jb      .Lp3_v8

.Lp3_v4:
        cmp     %r13, %rcx
        jae     .Lp3_red
.Lp3_v4l:
        vmovupd (%r12,%rcx,8), %ymm2
        vmovupd (%r11,%rcx,8), %ymm4
        vfmadd231pd %ymm2, %ymm4, %ymm0
        add     $4, %rcx
        cmp     %r13, %rcx
        jb      .Lp3_v4l

.Lp3_red:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     # xmm0 = dot (vector part)

        cmp     %r14, %rcx
        jae     .Lp3_store
.Lp3_t1:
        vmovsd  (%r12,%rcx,8), %xmm2
        vmovsd  (%r11,%rcx,8), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm0
        add     $1, %rcx
        cmp     %r14, %rcx
        jb      .Lp3_t1

.Lp3_store:
        vmovsd  (%r9,%rbx,8), %xmm1
        vfmadd231sd %xmm14, %xmm0, %xmm1    # w[i] += alpha*dot
        vmovsd  %xmm1, (%r9,%rbx,8)

        lea     (%r12,%r14,8), %r12
        add     $1, %rbx
        cmp     %r14, %rbx
        jb      .Lp3_row

.Lret:
        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
