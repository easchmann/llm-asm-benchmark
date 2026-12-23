# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Arguments:
#   rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
#   stack: w, x, y, z

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %r10          # w
        movq    56(%rsp), %r11          # x
        movq    64(%rsp), %r12          # y
        movq    72(%rsp), %r13          # z

        movq    %rdi, %rbx
        andq    $-4, %rbx               # rbx = n rounded down to multiple of 4

        # ---------- Step 1: A += u1 v1^T + u2 v2^T ----------
        movq    %rsi, %rax              # row pointer
        xorq    %r14, %r14              # i
.L1_i:
        vbroadcastsd (%rdx,%r14,8), %ymm2   # u1[i]
        vbroadcastsd (%r8,%r14,8), %ymm3    # u2[i]
        xorq    %r15, %r15              # j
        cmpq    %rbx, %r15
        jge     .L1_tail
.L1_vec:
        vmovupd (%rcx,%r15,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  (%rax,%r15,8), %ymm4, %ymm4
        vmovupd (%r9,%r15,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rax,%r15,8)
        addq    $4, %r15
        cmpq    %rbx, %r15
        jl      .L1_vec
.L1_tail:
        cmpq    %rdi, %r15
        jge     .L1_next
.L1_scalar:
        vmovsd  (%rcx,%r15,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%rax,%r15,8), %xmm4, %xmm4
        vmovsd  (%r9,%r15,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rax,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L1_scalar
.L1_next:
        leaq    (%rax,%rdi,8), %rax
        incq    %r14
        cmpq    %rdi, %r14
        jl      .L1_i

        # ---------- Step 2: x += beta * A^T y ; x += z ----------
        vbroadcastsd %xmm1, %ymm6       # beta
        movq    %rsi, %rax
        xorq    %r14, %r14              # j (row)
.L2_j:
        vbroadcastsd (%r12,%r14,8), %ymm3   # y[j]
        xorq    %r15, %r15              # i (column)
        cmpq    %rbx, %r15
        jge     .L2_tail
.L2_vec:
        vmulpd  (%rax,%r15,8), %ymm6, %ymm4  # beta*A[j][i]
        vmulpd  %ymm3, %ymm4, %ymm4          # *y[j]
        vaddpd  (%r11,%r15,8), %ymm4, %ymm4  # x[i] + ...
        vmovupd %ymm4, (%r11,%r15,8)
        addq    $4, %r15
        cmpq    %rbx, %r15
        jl      .L2_vec
.L2_tail:
        cmpq    %rdi, %r15
        jge     .L2_next
.L2_scalar:
        vmulsd  (%rax,%r15,8), %xmm6, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%r11,%r15,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L2_scalar
.L2_next:
        leaq    (%rax,%rdi,8), %rax
        incq    %r14
        cmpq    %rdi, %r14
        jl      .L2_j

        # x += z
        xorq    %r15, %r15
        cmpq    %rbx, %r15
        jge     .L2z_tail
.L2z_vec:
        vmovupd (%r11,%r15,8), %ymm4
        vaddpd  (%r13,%r15,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%r15,8)
        addq    $4, %r15
        cmpq    %rbx, %r15
        jl      .L2z_vec
.L2z_tail:
        cmpq    %rdi, %r15
        jge     .L3_start
.L2z_scalar:
        vmovsd  (%r11,%r15,8), %xmm4
        vaddsd  (%r13,%r15,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%r15,8)
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L2z_scalar

        # ---------- Step 3: w += alpha * A x ----------
.L3_start:
        movq    %rsi, %rax
        xorq    %r14, %r14              # i
.L3_i:
        vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator
        xorq    %r15, %r15
        cmpq    %rbx, %r15
        jge     .L3_reduce
.L3_vec:
        vmovupd (%rax,%r15,8), %ymm5
        vmulpd  (%r11,%r15,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $4, %r15
        cmpq    %rbx, %r15
        jl      .L3_vec
.L3_reduce:
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4     # scalar sum in xmm4
        cmpq    %rdi, %r15
        jge     .L3_store
.L3_scalar:
        vmovsd  (%rax,%r15,8), %xmm5
        vmulsd  (%r11,%r15,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        incq    %r15
        cmpq    %rdi, %r15
        jl      .L3_scalar
.L3_store:
        vmulsd  %xmm0, %xmm4, %xmm4     # alpha * dot
        vaddsd  (%r10,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r10,%r14,8)
        leaq    (%rax,%rdi,8), %rax
        incq    %r14
        cmpq    %rdi, %r14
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
