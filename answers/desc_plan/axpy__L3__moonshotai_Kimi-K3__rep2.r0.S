# axpy.S
# void axpy(long n, double a, const double *x, double *y)
# Computes y[i] += a * x[i] for i in [0, n), in place.
#
# System V AMD64:
#   rdi  = n   (long, >= 1)
#   xmm0 = a   (double)
#   rsi  = x   (const double *)
#   rdx  = y   (double *)
#
# Register use:
#   rax  = n4 = n & -4   (elements handled by the 4-wide loop)
#   rcx  = i (element index, advances 4 / 2 / 1)
#   r8   = remaining element count in the tail
#   ymm0 = a splat to all 4 lanes (xmm0 = (a,a) for the tail)
#   ymm1/xmm1 = scratch
#
# No callee-saved registers are touched; no stack frame.

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    # Splat a into all four lanes of ymm0 (AVX2 vbroadcastsd).
    # xmm0 then holds (a,a) for the 2-wide and scalar tail steps.
    vbroadcastsd    %xmm0, %ymm0

    movq            %rdi, %rax
    andq            $-4, %rax           # rax = n rounded down to multiple of 4
    xorl            %ecx, %ecx          # i = 0

    testq           %rax, %rax
    jz              .Ltail              # n < 4: straight to tail

    # Main loop: 4 doubles (32 bytes) per iteration.
    # Runs floor(n/4) times; exits with rcx = rax.
    .p2align 4
.Lloop:
    vmovupd         (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
    vmulpd          %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vaddpd          (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd         %ymm1, (%rdx,%rcx,8)    # y[i..i+3] = ymm1
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jl              .Lloop

.Ltail:
    # Remainder: r8 = n - i, in {0,1,2,3}.
    movq            %rdi, %r8
    subq            %rcx, %r8

    # Pair step: 2 doubles (128-bit), at most once.
    cmpq            $2, %r8
    jl              .Lscalar_check
    vmovupd         (%rsi,%rcx,8), %xmm1    # xmm1 = x[i..i+1]
    vmulpd          %xmm0, %xmm1, %xmm1     # xmm1 = a * x[i..i+1]
    vaddpd          (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i..i+1]
    vmovupd         %xmm1, (%rdx,%rcx,8)    # y[i..i+1] = xmm1
    addq            $2, %rcx
    subq            $2, %r8

.Lscalar_check:
    # Scalar step: 1 double, at most once.
    cmpq            $1, %r8
    jl              .Ldone
    vmovsd          (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    vmulsd          %xmm0, %xmm1, %xmm1     # xmm1 = a * x[i]
    vaddsd          (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd          %xmm1, (%rdx,%rcx,8)    # y[i] = xmm1

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
