# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# SysV arguments:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp (not used), r8 = x, r9 = y
#
# For each row i:
#   y[i] = alpha * dot(A[i,:], x) + beta * dot(B[i,:], x)

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rcx
        andq    $-4, %rcx               # rcx = n rounded down to a multiple of 4
        xorq    %r11, %r11              # r11 = i

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     # sum for A row
        vxorpd  %ymm3, %ymm3, %ymm3     # sum for B row
        xorq    %rax, %rax              # rax = j

        # Main loop: 4 elements per iteration
.Lvec:
        cmpq    %rcx, %rax
        jae     .Lvec_done
        vmovupd (%r8,%rax,8), %ymm6     # x[j..j+3]
        vmulpd  (%rsi,%rax,8), %ymm6, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  (%rdx,%rax,8), %ymm6, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %rax
        jmp     .Lvec

.Lvec_done:
        # Add the four lanes of each sum together
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        # Remaining elements, one at a time
.Ltail:
        cmpq    %rdi, %rax
        jae     .Ltail_done
        vmovsd  (%r8,%rax,8), %xmm6
        vmulsd  (%rsi,%rax,8), %xmm6, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  (%rdx,%rax,8), %xmm6, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        incq    %rax
        jmp     .Ltail

.Ltail_done:
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * sumA
        vmulsd  %xmm1, %xmm3, %xmm3     # beta  * sumB
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r11,8)     # y[i]

        leaq    (%rsi,%rdi,8), %rsi     # next row of A
        leaq    (%rdx,%rdi,8), %rdx     # next row of B
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
