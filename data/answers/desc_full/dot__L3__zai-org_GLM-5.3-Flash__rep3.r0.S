# double dot(long n, const double *x, const double *y)
# Computes the dot product of x[0..n-1] and y[0..n-1].
# Uses AVX (YMM) to process 4 doubles per iteration, scalar tail for the rest.

    .text
    .globl dot
    .type  dot, @function
dot:
    # %rdi = n, %rsi = x, %rdx = y
    vxorpd  %xmm0, %xmm0, %xmm0        # accumulator = 0

.Lloop4:
    cmp     $4, %rdi                   # while (n >= 4) process 4 doubles
    jb      .Ltail
    vmovupd (%rsi), %ymm1              # load 4 doubles from x (unaligned ok)
    vmovupd (%rdx), %ymm2              # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1        # element-wise products
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    add     $32, %rsi                  # advance x by 4 doubles
    add     $32, %rdx                  # advance y by 4 doubles
    sub     $4, %rdi
    jmp     .Lloop4

.Ltail:
    test    %rdi, %rdi
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm1              # load one double from x
    vmulsd  (%rdx), %xmm1, %xmm1      # multiply with corresponding y element
    vaddsd  %xmm1, %xmm0, %xmm0        # accumulate
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Lreduce:
    # horizontal reduction: sum the 4 lanes of %ymm0 into %xmm0
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = lanes 2,3
    vaddpd  %xmm1, %xmm0, %xmm0        # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0 = [a0+a2+a1+a3 (low), ...]
    vhaddpd %xmm0, %xmm0, %xmm0        # final sum in low 64 bits

    # zero the upper half of ymm0 to avoid leaving dirty ymm state
    vzeroupper
    ret
    .size dot, .-dot
