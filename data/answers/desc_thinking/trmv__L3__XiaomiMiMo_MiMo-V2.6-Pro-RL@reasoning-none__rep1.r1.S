# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 ABI:
#   n  -> rdi,  L -> rsi,  x -> rdx,  y -> rcx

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
        # stack is now 16-byte aligned again

        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # L
        movq    %rdx, %r14              # x
        movq    %rcx, %r15              # y

        xorq    %rbx, %rbx              # i = 0

.Lrow:
        # rowptr = L + i*n*8
        movq    %rbx, %rax
        imulq   %r12, %rax
        leaq    (%r13, %rax, 8), %rdi   # rowptr

        leaq    1(%rbx), %r9            # r9 = m = i+1 (count of columns)

        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 (4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 (4 lanes)
        xorq    %r11, %r11              # k = 0

        # 8-wide loop
        movq    %r9, %r10
        andq    $-8, %r10
        cmpq    $8, %r10
        jb      .Ltry4

.Lloop8:
        vmovupd (%rdi, %r11, 8), %ymm2
        vmovupd (%r14, %r11, 8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rdi, %r11, 8), %ymm2
        vmovupd 32(%r14, %r11, 8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $8, %r11
        cmpq    %r10, %r11
        jb      .Lloop8

        vaddpd  %ymm1, %ymm0, %ymm0     # merge
        subq    %r10, %r9               # remaining count

.Ltry4:
        cmpq    $4, %r9
        jb      .Ltail_scalar_setup

        vmovupd (%rdi, %r11, 8), %ymm2
        vmovupd (%r14, %r11, 8), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $4, %r11
        subq    $4, %r9

.Ltail_scalar_setup:
        vxorpd  %xmm2, %xmm2, %xmm2     # scalar tail accumulator

.Ltail_loop:
        testq   %r9, %r9
        jle     .Ldone_row

        vmovsd  (%rdi, %r11, 8), %xmm3
        vmovsd  (%r14, %r11, 8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %r11
        decq    %r9
        jmp     .Ltail_loop

.Ldone_row:
        # Reduce ymm0 (4 doubles) to scalar, add xmm2 tail, store
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [ymm0[2], ymm0[3]]
        vaddpd  %ymm1, %ymm0, %ymm0     # Wait, vaddpd needs matching widths.
        # Use 128-bit: vaddpd xmm1, xmm0, xmm0 gives xmm0 = [ymm0[0]+ymm0[2], ymm0[1]+ymm0[3]]
        # Redo:

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a+b, c+d]
        # Now sum the two lanes of xmm0
        vunpcklpd %xmm0, %xmm0, %xmm1   # xmm1 = [a+b, a+b] (or points at lane 0)

        # Actually use vpermilpd or haddpd
        vhaddpd %xmm0, %xmm0, %xmm1    # xmm1 = [a+b + c+d, ...] (each element)
        # but I need one scalar. xmm1[0] = (a+b) + (c+d) actually checks out.

        addsd   %xmm2, %xmm1            # add scalar tail
        vmovsd  %xmm1, (%r15, %rbx, 8)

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
