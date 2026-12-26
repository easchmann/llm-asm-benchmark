# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
# r8 = u2, r9 = v2, stack: w, x, y, z

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r10          # w
        movq    64(%rsp), %r11          # x
        movq    72(%rsp), %r15          # y
        movq    80(%rsp), %rbp          # z

        vmovapd %xmm0, %xmm14           # alpha
        vmovapd %xmm1, %xmm15           # beta

        leaq    0(,%rdi,8), %r14        # row stride in bytes
        movq    %rdi, %r13
        andq    $-4, %r13               # n rounded down to multiple of 4

# ---------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------
        movq    %rsi, %r12
        xorl    %ebx, %ebx
.L1row:
        vbroadcastsd (%rdx,%rbx,8), %ymm1
        vbroadcastsd (%r8,%rbx,8), %ymm2
        xorl    %eax, %eax
.L1v:
        cmpq    %r13, %rax
        jge     .L1s
        vmovupd (%rcx,%rax,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%rax,8), %ymm3, %ymm3
        vmovupd (%r9,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .L1v
.L1s:
        cmpq    %rdi, %rax
        jge     .L1n
        vmovsd  (%rcx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  (%r9,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%rax,8)
        incq    %rax
        jmp     .L1s
.L1n:
        addq    %r14, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .L1row

# ---------- Step 2+3: x[i] = (x[i] + beta * sum_j A[j][i]*y[j]) + z[i] ----------
        vbroadcastsd %xmm15, %ymm13
        xorl    %ebx, %ebx
.L2v:
        cmpq    %r13, %rbx
        jge     .L2s
        leaq    (%rsi,%rbx,8), %r12
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.L2vj:
        vbroadcastsd (%r15,%rax,8), %ymm1
        vmulpd  (%r12), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r14, %r12
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L2vj
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  (%r11,%rbx,8), %ymm0, %ymm0
        vaddpd  (%rbp,%rbx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rbx,8)
        addq    $4, %rbx
        jmp     .L2v
.L2s:
        cmpq    %rdi, %rbx
        jge     .L4start
        leaq    (%rsi,%rbx,8), %r12
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %eax, %eax
.L2sj:
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  (%r12), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r14, %r12
        incq    %rax
        cmpq    %rdi, %rax
        jl      .L2sj
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  (%r11,%rbx,8), %xmm0, %xmm0
        vaddsd  (%rbp,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbx,8)
        incq    %rbx
        jmp     .L2s

# ---------- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ----------
.L4start:
        movq    %rsi, %r12
        xorl    %ebx, %ebx
.L4row:
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.L4v:
        cmpq    %r13, %rax
        jge     .L4h
        vmovupd (%r12,%rax,8), %ymm1
        vmulpd  (%r11,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .L4v
.L4h:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.L4s:
        cmpq    %rdi, %rax
        jge     .L4d
        vmovsd  (%r12,%rax,8), %xmm1
        vmulsd  (%r11,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .L4s
.L4d:
        vmulsd  %xmm14, %xmm0, %xmm0
        vaddsd  (%r10,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rbx,8)
        addq    %r14, %r12
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .L4row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
