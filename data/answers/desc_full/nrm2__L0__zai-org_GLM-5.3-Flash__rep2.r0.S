# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]*x[i]) for i in [0, n).
# Returns result in xmm0.
# Uses AVX (128/256-bit) for the main loop, scalar SSE for the remainder.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # %rdi = n, %rsi = x
    # %r8  = number of elements processed in the vector loop (n & ~3)
    # %rcx = current element index
    # %ymm1/%xmm1 = running sum of squares

    mov     %rdi, %r8               # r8 = n
    and     $-4, %r8                # r8 = n rounded down to multiple of 4

    vxorpd  %xmm1, %xmm1, %xmm1    # sum = 0 (VEX 128-bit op zeroes full ymm1)
    xor     %ecx, %ecx              # i = 0

    test    %r8, %r8
    je      .Ltail                  # n < 4 -> scalar path only

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm0   # load 4 doubles (alignment not required)
    vmulpd  %ymm0, %ymm0, %ymm0    # square each element
    vaddpd  %ymm0, %ymm1, %ymm1    # accumulate
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lvec_loop

    # Horizontal reduction of ymm1 -> xmm1
    vextractf128 $1, %ymm1, %xmm2  # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = [a0+a2, a1+a3]
    vzeroupper

.Ltail:
    cmp     %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm0   # load x[i]
    vmulsd  %xmm0, %xmm0, %xmm0    # x[i]*x[i]
    vaddsd  %xmm0, %xmm1, %xmm1    # accumulate
    inc     %rcx
    jmp     .Ltail

.Ldone:
    # Final horizontal add of the two remaining lanes
    vunpckhpd %xmm1, %xmm1, %xmm0 # xmm0 = xmm1[1]
    vaddsd  %xmm0, %xmm1, %xmm1    # full sum of squares
    vsqrtsd %xmm1, %xmm0, %xmm0    # sqrt(sum)
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
