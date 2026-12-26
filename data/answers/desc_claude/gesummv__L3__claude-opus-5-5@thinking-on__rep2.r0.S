# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
#
# Register use:
#   rax = column index j
#   rcx = loop limit (n rounded down to 8, then to 4)
#   r10 = row stride in bytes (n*8)
#   r11 = row index i
#   ymm2, ymm7 = accumulators for the A row
#   ymm3, ymm8 = accumulators for the B row
#
# Uses AVX/AVX2 only. No FMA, because it is a separate extension.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        leaq    0(,%rdi,8), %r10          # row stride in bytes
        xorq    %r11, %r11                # i = 0
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        xorq    %rax, %rax                # j = 0

        # main loop: 8 columns per iteration
        movq    %rdi, %rcx
        andq    $-8, %rcx
        cmpq    %rcx, %rax
        jge     .Lloop4_setup
.Lloop8:
        vmovupd (%r8,%rax,8), %ymm4
        vmovupd 32(%r8,%rax,8), %ymm9
        vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
        vmulpd  32(%rsi,%rax,8), %ymm9, %ymm10
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm10, %ymm7, %ymm7
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
        vmulpd  32(%rdx,%rax,8), %ymm9, %ymm11
        vaddpd  %ymm6, %ymm3, %ymm3
        vaddpd  %ymm11, %ymm8, %ymm8
        addq    $8, %rax
        cmpq    %rcx, %rax
        jl      .Lloop8

.Lloop4_setup:
        # 4 columns per iteration
        movq    %rdi, %rcx
        andq    $-4, %rcx
        cmpq    %rcx, %rax
        jge     .Lreduce
.Lloop4:
        vmovupd (%r8,%rax,8), %ymm4
        vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %rcx, %rax
        jl      .Lloop4

.Lreduce:
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        # horizontal sum of ymm2 into the low lane
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        # horizontal sum of ymm3 into the low lane
        vextractf128 $1, %ymm3, %xmm6
        vaddpd  %xmm6, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3

        # scalar tail for the remaining 0-3 columns
        cmpq    %rdi, %rax
        jge     .Lstore
.Ltail:
        vmovsd  (%r8,%rax,8), %xmm4
        vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ltail

.Lstore:
        vmulsd  %xmm0, %xmm2, %xmm2       # alpha * (A x)[i]
        vmulsd  %xmm1, %xmm3, %xmm3       # beta  * (B x)[i]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r11,8)       # y[i]

        addq    %r10, %rsi                # next row of A
        addq    %r10, %rdx                # next row of B
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
