# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
# SysV: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    leaq    (,%rdi,8), %r10          # row stride in bytes
    movq    %rdi, %rax
    andq    $-4, %rax                # n rounded down to multiple of 4
    xorq    %r11, %r11               # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2      # acc for A*x
    vxorpd  %ymm3, %ymm3, %ymm3      # acc for B*x
    xorq    %rdx, %rdx               # dummy to keep layout? (not used)
    .p2align 4
    jmp     .Lrow_go
.Lrow_go:
    ret
    .size   gesummv, .-gesummv
