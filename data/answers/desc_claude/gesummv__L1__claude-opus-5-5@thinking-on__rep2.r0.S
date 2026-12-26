# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# System V arguments:
#   rdi = n          xmm0 = alpha     xmm1 = beta
#   rsi = A          rdx  = B         rcx  = tmp
#   r8  = x          r9   = y
#
# Register use inside the function:
#   r10 = i (row index)
#   r11 = j (column index)
#   rax = n rounded down to a multiple of 4 (vector loop bound)
#   rsi, rdx = pointers to the start of row i of A and B
#   ymm2 = accumulator for A*x,  ymm3 = accumulator for B*x
#
# Uses AVX only (no FMA), so it runs on any AVX-capable CPU.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax               # rax = n & ~3
        xorq    %r10, %r10              # i = 0

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     # A-row accumulator = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # B-row accumulator = 0
        xorq    %r11, %r11              # j = 0

        # Vector loop: 4 columns per iteration.
.Lvec:
        cmpq    %rax, %r11
        jge     .Lred
        vmovupd (%r8,%r11,8), %ymm4             # x[j..j+3]
        vmulpd  (%rsi,%r11,8), %ymm4, %ymm5     # A[i][j..j+3] * x
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm6     # B[i][j..j+3] * x
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec

        # Horizontal reduction of the 4 lanes into the low lane.
.Lred:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2             # xmm2 = sum for A row

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3             # xmm3 = sum for B row

        # Scalar tail: the remaining 0-3 columns.
.Ltail:
        cmpq    %rdi, %r11
        jge     .Lstore
        vmovsd  (%r8,%r11,8), %xmm4             # x[j]
        vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmulsd  (%rdx,%r11,8), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3
        incq    %r11
        jmp     .Ltail

        # tmp[i] = sumA;  y[i] = alpha*sumA + beta*sumB
.Lstore:
        vmovsd  %xmm2, (%rcx,%r10,8)
        vmulsd  %xmm0, %xmm2, %xmm2
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)

        # Advance A and B to the next row.
        leaq    (%rsi,%rdi,8), %rsi
        leaq    (%rdx,%rdi,8), %rdx
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
