# void trmv(long n, const double *L, const double *x, double *y)
# rdi=n, rsi=L, rdx=x, rcx=y
#
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12          # n
        movq    %rsi, %r13          # L
        movq    %rdx, %r14          # x
        movq    %rcx, %r15          # y

        xorl    %ebx, %ebx          # i = 0

.Lrow:
        # Compute row_ptr = L + i*n*8
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r13,%rax,8), %rdi # row_ptr

        # m = i+1 (number of elements to sum)
        leal    1(%rbx), %r9d

        vxorpd  %ymm0, %ymm0, %ymm0   # acc for 4 doubles
        vxorpd  %ymm1, %ymm1, %ymm1   # acc for 4 more doubles

        xorl    %r11d, %r11d           # k = 0

        # Process 8 elements at a time
        movq    %r9, %r10
        andq    $-8, %r10
        jz      .Ltry4

.Lloop8:
        vmovupd (%rdi,%r11,8), %ymm2
        vmovupd (%r14,%r11,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rdi,%r11,8), %ymm2
        vmovupd 32(%r14,%r11,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %r11
        cmpq    %r10, %r11
        jb      .Lloop8

        vaddpd  %ymm1, %ymm0, %ymm0
        subq    %r10, %r9

.Ltry4:
        cmpq    $4, %r9
        jb      .Ltail

        vmovupd (%rdi,%r11,8), %ymm2
        vmovupd (%r14,%r11,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r11
        subq    $4, %r9

.Ltail:
        # Scalar tail
        vxorpd  %xmm2, %xmm2, %xmm2

.Ltail_loop:
        testq   %r9, %r9
        jle     .Lreduce

        vmovsd  (%rdi,%r11,8), %xmm3
        vmovsd  (%r14,%r11,8), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %r11
        decq    %r9
        jmp     .Ltail_loop

.Lreduce:
        # Reduce ymm0 (4 doubles) to scalar
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
        vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = 2 sums
        vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = a+b+c+d
        vaddsd  %xmm2, %xmm0, %xmm0      # add scalar tail
        vmovsd  %xmm0, (%r15,%rbx,8)

        incq    %rbx
        cmpq    %r12, %rbx
        jb      .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   trmv, .-trmv
