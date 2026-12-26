    .text
    .globl  dot
    .type   dot, @function
dot:
    # rdi = n (>= 1), rsi = x, rdx = y, result returned in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0       # 4-lane accumulator = +0.0

    movq    %rdi, %rcx                # rcx = n
    shrq    $2, %rcx                  # rcx = n >> 2 (vector trip count)
    je      .Lreduce                  # skip vector loop if n < 4

.Lvec_loop:
    vmovupd (%rsi), %ymm1             # load 4 doubles from x
    vmovupd (%rdx), %ymm2             # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = x[i]*y[i] per lane
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate per-lane partial sums
    addq    $32, %rsi                 # advance x by 4 elements
    addq    $32, %rdx                 # advance y by 4 elements
    decq    %rcx
    jne     .Lvec_loop

.Lreduce:
    # horizontal reduction of ymm0 into xmm0 (bits 63:0)
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits of accumulator
    vaddpd  %xmm1, %xmm0, %xmm0       # fold: lanes 0,1 hold two partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1[63:0] = xmm0[127:64]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[63:0] = total so far

    movq    %rdi, %rax                # rax = n
    andq    $3, %rax                  # rax = n & 3 (tail trip count)
    je      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm1             # load one double from x
    vmulsd  (%rdx), %xmm1, %xmm1      # xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .Ltail_loop

.Ldone:
    vzeroupper                        # avoid SSE/AVX transition penalties
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
