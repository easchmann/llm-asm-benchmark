# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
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

        movq    56(%rsp), %rbx          # u2
        movq    64(%rsp), %rbp          # v2
        movq    72(%rsp), %r12          # w
        movq    80(%rsp), %r13          # x
        movq    88(%rsp), %r14          # y
        movq    96(%rsp), %r15          # z

        movq    %rdi, %r11              # n
        vmovaps %xmm0, %xmm15           # alpha
        vmovaps %xmm1, %xmm14           # beta

# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
        xorl    %r10d, %r10d
.L1_outer:
        vbroadcastsd (%r8,%r10,8), %ymm2        # u1[i]
        vmovsd  (%rbx,%r10,8), %xmm3            # u2[i]
        vbroadcastsd %xmm3, %ymm3

        movq    %r10, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax,8), %rsi             # row i of A
        movq    %r11, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
.L1_vec:
        cmpq    %rax, %rdx
        jge     .L1_tail
        vmovupd (%rsi,%rdx,8), %ymm0
        vmovupd (%r9,%rdx,8), %ymm1             # v1[j..]
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rbp,%rdx,8), %ymm4            # v2[j..]
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rdx,8)
        addq    $4, %rdx
        jmp     .L1_vec
.L1_tail:
        cmpq    %r11, %rdx
        jge     .L1_next
        vmovsd  (%rsi,%rdx,8), %xmm0
        vmovsd  (%r9,%rdx,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rbp,%rdx,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rdx,8)
        incq    %rdx
        jmp     .L1_tail
.L1_next:
        incq    %r10
        cmpq    %r11, %r10
        jl      .L1_outer

# x[i] += beta * sum_j A[j][i]*y[j]   (swapped loops for contiguous A rows)
        xorl    %r10d, %r10d
.L2_outer:
        movq    %r10, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax,8), %rsi             # row j of A
        vmovsd  (%r14,%r10,8), %xmm3            # y[j]
        vmulsd  %xmm14, %xmm3, %xmm3            # beta*y[j]
        vbroadcastsd %xmm3, %ymm0
        movq    %r11, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
.L2_vec:
        cmpq    %rax, %rdx
        jge     .L2_tail
        vmovupd (%r13,%rdx,8), %ymm2            # x[i..]
        vmovupd (%rsi,%rdx,8), %ymm1            # A[j][i..]
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rdx,8)
        addq    $4, %rdx
        jmp     .L2_vec
.L2_tail:
        cmpq    %r11, %rdx
        jge     .L2_next
        vmovsd  (%rsi,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rdx,8)
        incq    %rdx
        jmp     .L2_tail
.L2_next:
        incq    %r10
        cmpq    %r11, %r10
        jl      .L2_outer

# x[i] += z[i]
        movq    %r11, %rax
        andq    $-4, %rax
        xorl    %edx, %edx
.L3_vec:
        cmpq    %rax, %rdx
        jge     .L3_tail
        vmovupd (%r13,%rdx,8), %ymm0
        vaddpd  (%r15,%rdx,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rdx,8)
        addq    $4, %rdx
        jmp     .L3_vec
.L3_tail:
        cmpq    %r11, %rdx
        jge     .L4_start
        vmovsd  (%r13,%rdx,8), %xmm0
        vaddsd  (%r15,%rdx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rdx,8)
        incq    %rdx
        jmp     .L3_tail

# w[i] += alpha * sum_j A[i][j]*x[j]
.L4_start:
        xorl    %r10d, %r10d
.L4_outer:
        movq    %r10, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax,8), %rsi             # row i of A
        movq    %r11, %rax
        andq    $-4, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm3, %xmm3, %xmm3
        xorl    %edx, %edx
.L4_vec:
        cmpq    %rax, %rdx
        jge     .L4_tail
        vmovupd (%rsi,%rdx,8), %ymm1
        vmovupd (%r13,%rdx,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rdx
        jmp     .L4_vec
.L4_tail:
        cmpq    %r11, %rdx
        jge     .L4_hsum
        vmovsd  (%rsi,%rdx,8), %xmm1
        vmovsd  (%r13,%rdx,8), %xmm5
        vmulsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        incq    %rdx
        jmp     .L4_tail
.L4_hsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0            # *alpha
        vmovsd  (%r12,%r10,8), %xmm1            # w[i]
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%r10,8)
        incq    %r10
        cmpq    %r11, %r10
        jl      .L4_outer

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
.Lend:
        .size   gemver, .Lend - gemver
