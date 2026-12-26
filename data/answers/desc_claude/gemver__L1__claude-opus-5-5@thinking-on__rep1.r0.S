# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
#       r8=u2, r9=v2, stack: w, x, y, z

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        # stack args now at: w=48, x=56, y=64, z=72 (%rsp)

        leaq    0(,%rdi,8), %r14            # row stride in bytes

        # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
        movq    %rsi, %r12                  # row pointer
        xorl    %ebx, %ebx                  # i
.Ls1_row:
        vbroadcastsd (%rdx,%rbx,8), %ymm2   # u1[i]
        vbroadcastsd (%r8,%rbx,8), %ymm3    # u2[i]
        xorl    %r13d, %r13d                # j
.Ls1_vec:
        leaq    4(%r13), %rax
        cmpq    %rdi, %rax
        ja      .Ls1_tail
        vmulpd  (%rcx,%r13,8), %ymm2, %ymm4
        vaddpd  (%r12,%r13,8), %ymm4, %ymm4
        vmulpd  (%r9,%r13,8), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r12,%r13,8)
        movq    %rax, %r13
        jmp     .Ls1_vec
.Ls1_tail:
        cmpq    %rdi, %r13
        jae     .Ls1_next
        vmulsd  (%rcx,%r13,8), %xmm2, %xmm4
        vaddsd  (%r12,%r13,8), %xmm4, %xmm4
        vmulsd  (%r9,%r13,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%r13,8)
        incq    %r13
        jmp     .Ls1_tail
.Ls1_next:
        addq    %r14, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .Ls1_row

        # ---------------- Step 2: x += beta * A^T y ----------------
        movq    56(%rsp), %r15              # x
        movq    64(%rsp), %r10              # y
        vbroadcastsd %xmm1, %ymm3           # beta
        xorl    %ebx, %ebx                  # column block start i
.Ls2_16:
        leaq    16(%rbx), %rax
        cmpq    %rdi, %rax
        ja      .Ls2_4
        leaq    (%rsi,%rbx,8), %r12
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        xorl    %r13d, %r13d
.Ls2_16j:
        vbroadcastsd (%r10,%r13,8), %ymm2
        vmulpd  (%r12), %ymm2, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmulpd  32(%r12), %ymm2, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5
        vmulpd  64(%r12), %ymm2, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  96(%r12), %ymm2, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        addq    %r14, %r12
        incq    %r13
        cmpq    %rdi, %r13
        jb      .Ls2_16j
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r15,%rbx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rbx,8)
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  32(%r15,%rbx,8), %ymm5, %ymm5
        vmovupd %ymm5, 32(%r15,%rbx,8)
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  64(%r15,%rbx,8), %ymm6, %ymm6
        vmovupd %ymm6, 64(%r15,%rbx,8)
        vmulpd  %ymm3, %ymm7, %ymm7
        vaddpd  96(%r15,%rbx,8), %ymm7, %ymm7
        vmovupd %ymm7, 96(%r15,%rbx,8)
        addq    $16, %rbx
        jmp     .Ls2_16
.Ls2_4:
        leaq    4(%rbx), %rax
        cmpq    %rdi, %rax
        ja      .Ls2_1
        leaq    (%rsi,%rbx,8), %r12
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %r13d, %r13d
.Ls2_4j:
        vbroadcastsd (%r10,%r13,8), %ymm2
        vmulpd  (%r12), %ymm2, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        addq    %r14, %r12
        incq    %r13
        cmpq    %rdi, %r13
        jb      .Ls2_4j
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r15,%rbx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rbx,8)
        addq    $4, %rbx
        jmp     .Ls2_4
.Ls2_1:
        cmpq    %rdi, %rbx
        jae     .Ls3
        leaq    (%rsi,%rbx,8), %r12
        vxorpd  %xmm4, %xmm4, %xmm4
        xorl    %r13d, %r13d
.Ls2_1j:
        vmovsd  (%r10,%r13,8), %xmm2
        vmulsd  (%r12), %xmm2, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4
        addq    %r14, %r12
        incq    %r13
        cmpq    %rdi, %r13
        jb      .Ls2_1j
        vmulsd  %xmm1, %xmm4, %xmm4
        vaddsd  (%r15,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r15,%rbx,8)
        incq    %rbx
        jmp     .Ls2_1

        # ---------------- Step 3: x += z ----------------
.Ls3:
        movq    72(%rsp), %r10              # z
        xorl    %ebx, %ebx
.Ls3_vec:
        leaq    4(%rbx), %rax
        cmpq    %rdi, %rax
        ja      .Ls3_tail
        vmovupd (%r15,%rbx,8), %ymm4
        vaddpd  (%r10,%rbx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r15,%rbx,8)
        movq    %rax, %rbx
        jmp     .Ls3_vec
.Ls3_tail:
        cmpq    %rdi, %rbx
        jae     .Ls4
        vmovsd  (%r15,%rbx,8), %xmm4
        vaddsd  (%r10,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r15,%rbx,8)
        incq    %rbx
        jmp     .Ls3_tail

        # ---------------- Step 4: w += alpha * A x ----------------
.Ls4:
        movq    48(%rsp), %r11              # w
        movq    %rsi, %r12                  # row pointer
        xorl    %ebx, %ebx
.Ls4_row:
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %r13d, %r13d
.Ls4_vec:
        leaq    4(%r13), %rax
        cmpq    %rdi, %rax
        ja      .Ls4_red
        vmovupd (%r12,%r13,8), %ymm6
        vmulpd  (%r15,%r13,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        movq    %rax, %r13
        jmp     .Ls4_vec
.Ls4_red:
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
.Ls4_tail:
        cmpq    %rdi, %r13
        jae     .Ls4_store
        vmovsd  (%r12,%r13,8), %xmm6
        vmulsd  (%r15,%r13,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        incq    %r13
        jmp     .Ls4_tail
.Ls4_store:
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  (%r11,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rbx,8)
        addq    %r14, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .Ls4_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
