# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Arguments on entry:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack: 8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        # After 5 pushes: w = 48, x = 56, y = 64, z = 72 (all relative to %rsp)

        movq    %rdi, %rbx
        shlq    $3, %rbx                # rbx = row stride in bytes (n*8)
        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n rounded down to a multiple of 4

        # ---------- Step 1: A += u1 v1^T + u2 v2^T ----------
        xorq    %r12, %r12              # i = 0
        movq    %rsi, %r13              # r13 = &A[i][0]
.L1_i:
        vbroadcastsd (%rdx,%r12,8), %ymm2   # u1[i]
        vbroadcastsd (%r8,%r12,8), %ymm3    # u2[i]
        xorq    %r14, %r14              # j = 0
.L1_vec:
        cmpq    %rax, %r14
        jge     .L1_tail
        vmulpd  (%rcx,%r14,8), %ymm2, %ymm4
        vaddpd  (%r13,%r14,8), %ymm4, %ymm4
        vmulpd  (%r9,%r14,8), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .L1_vec
.L1_tail:
        cmpq    %rdi, %r14
        jge     .L1_next
        vmovsd  (%rcx,%r14,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r13,%r14,8), %xmm4, %xmm4
        vmovsd  (%r9,%r14,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%r14,8)
        incq    %r14
        jmp     .L1_tail
.L1_next:
        addq    %rbx, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L1_i

        # ---------- Step 2: x += beta * A^T y + z ----------
        movq    56(%rsp), %r10          # x
        movq    64(%rsp), %r11          # y
        vbroadcastsd %xmm1, %ymm1       # beta in all lanes
        xorq    %r12, %r12              # j = row index
        movq    %rsi, %r13              # r13 = &A[j][0]
.L2_j:
        vbroadcastsd (%r11,%r12,8), %ymm6   # y[j]
        xorq    %r14, %r14              # i = 0
.L2_vec:
        cmpq    %rax, %r14
        jge     .L2_tail
        vmulpd  (%r13,%r14,8), %ymm1, %ymm4 # beta * A[j][i]
        vmulpd  %ymm6, %ymm4, %ymm4         # * y[j]
        vaddpd  (%r10,%r14,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r10,%r14,8)
        addq    $4, %r14
        jmp     .L2_vec
.L2_tail:
        cmpq    %rdi, %r14
        jge     .L2_next
        vmovsd  (%r13,%r14,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  (%r10,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)
        incq    %r14
        jmp     .L2_tail
.L2_next:
        addq    %rbx, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L2_j

        # x += z
        movq    72(%rsp), %r15          # z
        xorq    %r14, %r14
.L2z_vec:
        cmpq    %rax, %r14
        jge     .L2z_tail
        vmovupd (%r10,%r14,8), %ymm4
        vaddpd  (%r15,%r14,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r10,%r14,8)
        addq    $4, %r14
        jmp     .L2z_vec
.L2z_tail:
        cmpq    %rdi, %r14
        jge     .L3_start
        vmovsd  (%r10,%r14,8), %xmm4
        vaddsd  (%r15,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)
        incq    %r14
        jmp     .L2z_tail

        # ---------- Step 3: w += alpha * A x ----------
.L3_start:
        movq    48(%rsp), %r15          # w
        vbroadcastsd %xmm0, %ymm0       # alpha in all lanes
        xorq    %r12, %r12              # i = 0
        movq    %rsi, %r13              # r13 = &A[i][0]
.L3_i:
        vxorpd  %ymm7, %ymm7, %ymm7     # accumulator
        xorq    %r14, %r14              # j = 0
.L3_vec:
        cmpq    %rax, %r14
        jge     .L3_hsum
        vmulpd  (%r13,%r14,8), %ymm0, %ymm4 # alpha * A[i][j]
        vmulpd  (%r10,%r14,8), %ymm4, %ymm4 # * x[j]
        vaddpd  %ymm4, %ymm7, %ymm7
        addq    $4, %r14
        jmp     .L3_vec
.L3_hsum:
        vextractf128 $1, %ymm7, %xmm8
        vaddpd  %xmm8, %xmm7, %xmm7
        vunpckhpd %xmm7, %xmm7, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7     # xmm7 = scalar sum
.L3_tail:
        cmpq    %rdi, %r14
        jge     .L3_next
        vmovsd  (%r13,%r14,8), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmulsd  (%r10,%r14,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        incq    %r14
        jmp     .L3_tail
.L3_next:
        vaddsd  (%r15,%r12,8), %xmm7, %xmm7
        vmovsd  %xmm7, (%r15,%r12,8)
        addq    %rbx, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jl      .L3_i

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
