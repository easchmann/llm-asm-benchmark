# gemver: AVX (VEX-encoded, no FMA, no AVX-512), GNU as, AT&T syntax, x86-64 SysV.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[j]    += beta * sum_i A[i][j]*y[i]   (row-wise axpy)
#          x[j]    += z[j]
# Phase 3: w[i]    += alpha * sum_j A[i][j]*x[j]

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        # Spill arguments to the local frame.
        # Stack args (w, x, y, z) sit at 152, 160, 168, 176 (%rsp) after the
        # 6 pushes and the 96-byte frame.
        mov     %rdi, 0(%rsp)           # n
        mov     %rsi, 8(%rsp)           # A
        mov     %rdx, 16(%rsp)          # u1
        mov     %rcx, 24(%rsp)          # v1
        mov     %r8,  32(%rsp)          # u2
        mov     %r9,  40(%rsp)          # v2
        mov     152(%rsp), %rax
        mov     %rax, 48(%rsp)          # w
        mov     160(%rsp), %rax
        mov     %rax, 56(%rsp)          # x
        mov     168(%rsp), %rax
        mov     %rax, 64(%rsp)          # y
        mov     176(%rsp), %rax
        mov     %rax, 72(%rsp)          # z
        vmovsd  %xmm0, 80(%rsp)         # alpha
        vmovsd  %xmm1, 88(%rsp)         # beta

        # Common loop state
        mov     %rdi, %r10              # r10 = n
        mov     %r10, %r11
        and     $-4, %r11               # r11 = n & ~3 (vector limit)
        mov     %r10, %r15
        shl     $3, %r15                # r15 = row stride in bytes (n*8)

        # ---------------- Phase 1: rank-2 update of A ----------------
        xor     %r13, %r13              # i = 0
        mov     8(%rsp), %r14           # r14 = row pointer = A
.Lp1_outer:
        cmp     %r10, %r13
        jge     .Lp1_done
        mov     16(%rsp), %rax          # u1
        vbroadcastsd (%rax,%r13,8), %ymm0   # a = u1[i]
        mov     32(%rsp), %rax          # u2
        vbroadcastsd (%rax,%r13,8), %ymm1   # b = u2[i]
        mov     24(%rsp), %rsi          # v1
        mov     40(%rsp), %rdi          # v2
        xor     %r12, %r12              # j = 0
.Lp1_vec:
        cmp     %r11, %r12
        jge     .Lp1_tail
        vmovupd (%rsi,%r12,8), %ymm2    # v1[j..j+3]
        vmulpd  %ymm0, %ymm2, %ymm2     # a*v1
        vmovupd (%rdi,%r12,8), %ymm3    # v2[j..j+3]
        vmulpd  %ymm1, %ymm3, %ymm3     # b*v2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd (%r14,%r12,8), %ymm4    # A row
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%r12,8)
        add     $4, %r12
        jmp     .Lp1_vec
.Lp1_tail:
        cmp     %r10, %r12
        jge     .Lp1_rowend
        vmovsd  (%rsi,%r12,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rdi,%r12,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r14,%r12,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%r12,8)
        add     $1, %r12
        jmp     .Lp1_tail
.Lp1_rowend:
        add     $1, %r13
        add     %r15, %r14
        jmp     .Lp1_outer
.Lp1_done:

        # ---------------- Phase 2: x += beta * A^T y ----------------
        xor     %r13, %r13
        mov     8(%rsp), %r14           # row pointer = A
.Lp2_outer:
        cmp     %r10, %r13
        jge     .Lp2_done
        mov     64(%rsp), %rax          # y
        vmovsd  (%rax,%r13,8), %xmm0    # y[i]
        vmulsd  88(%rsp), %xmm0, %xmm0  # t = beta*y[i]
        vunpcklpd %xmm0, %xmm0, %xmm0   # [t, t]
        vinsertf128 $1, %xmm0, %ymm0, %ymm0  # ymm0 = [t, t, t, t]
        mov     56(%rsp), %rsi          # x
        xor     %r12, %r12
.Lp2_vec:
        cmp     %r11, %r12
        jge     .Lp2_tail
        vmovupd (%r14,%r12,8), %ymm1    # A[i][j..j+3]
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rsi,%r12,8), %ymm2    # x[j..j+3]
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi,%r12,8)
        add     $4, %r12
        jmp     .Lp2_vec
.Lp2_tail:
        cmp     %r10, %r12
        jge     .Lp2_rowend
        vmovsd  (%r14,%r12,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rsi,%r12,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi,%r12,8)
        add     $1, %r12
        jmp     .Lp2_tail
.Lp2_rowend:
        add     $1, %r13
        add     %r15, %r14
        jmp     .Lp2_outer
.Lp2_done:

        # x[j] += z[j]
        mov     56(%rsp), %rsi          # x
        mov     72(%rsp), %rdx          # z
        xor     %r12, %r12
.Lz_vec:
        cmp     %r11, %r12
        jge     .Lz_tail
        vmovupd (%rsi,%r12,8), %ymm1
        vaddpd  (%rdx,%r12,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%r12,8)
        add     $4, %r12
        jmp     .Lz_vec
.Lz_tail:
        cmp     %r10, %r12
        jge     .Lz_done
        vmovsd  (%rsi,%r12,8), %xmm1
        vaddsd  (%rdx,%r12,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%r12,8)
        add     $1, %r12
        jmp     .Lz_tail
.Lz_done:

        # ---------------- Phase 3: w += alpha * A x ----------------
        xor     %r13, %r13
        mov     8(%rsp), %r14           # row pointer = A
        mov     56(%rsp), %rsi          # x
.Lp3_outer:
        cmp     %r10, %r13
        jge     .Lp3_done
        vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator
        xor     %r12, %r12
.Lp3_vec:
        cmp     %r11, %r12
        jge     .Lp3_red
        vmovupd (%r14,%r12,8), %ymm1    # A[i][j..j+3]
        vmulpd  (%rsi,%r12,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        add     $4, %r12
        jmp     .Lp3_vec
.Lp3_red:
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3     # xmm3[0] = dot partial sum
.Lp3_tail:
        cmp     %r10, %r12
        jge     .Lp3_store
        vmovsd  (%r14,%r12,8), %xmm1
        vmulsd  (%rsi,%r12,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        add     $1, %r12
        jmp     .Lp3_tail
.Lp3_store:
        mov     48(%rsp), %rax          # w
        vmulsd  80(%rsp), %xmm3, %xmm3  # alpha * dot
        vaddsd  (%rax,%r13,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rax,%r13,8)
        add     $1, %r13
        add     %r15, %r14
        jmp     .Lp3_outer
.Lp3_done:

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
