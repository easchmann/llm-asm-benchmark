    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y  (SysV AMD64)
    # result returned in xmm0

    vxorpd %ymm0, %ymm0, %ymm0        # ymm0 = four zero partial sums

    movq   %rdi, %rax
    andq   $-4, %rax                  # rax = n rounded down to multiple of 4
    xorl   %ecx, %ecx                 # rcx = i = 0

    # ---- vector loop: process 4 doubles per iteration ----
.Lvec_loop:
    cmpq   %rax, %rcx
    jae    .Lreduce                   # while (i < n & -4)
    vmovupd (%rsi,%rcx,8), %ymm1      # load x[i..i+3] (unaligned ok)
    vmovupd (%rdx,%rcx,8), %ymm2      # load y[i..i+3] (unaligned ok)
    vmulpd %ymm2, %ymm1, %ymm1        # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate into 4 partial sums
    addq   $4, %rcx
    jmp    .Lvec_loop

    # ---- reduce ymm0 to a scalar in xmm0's low lane ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (lanes 2,3)
    vaddpd %xmm1, %xmm0, %xmm0        # lanes: [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1 low = xmm0 high lane
    vaddsd %xmm1, %xmm0, %xmm0        # xmm0 low = total of 4 partial sums

    # ---- scalar loop: handle remaining n mod 4 elements ----
.Lscalar_loop:
    cmpq   %rdi, %rcx
    jae    .Ldone                     # while (i < n)
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq   %rcx
    jmp    .Lscalar_loop

.Ldone:
    vzeroupper                        # clear upper state, result stays in xmm0
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
