# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, result in xmm0.
# Uses AVX (256-bit) for the main loop, no AVX-512, no external calls.

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        # rax = n & -4  (largest multiple of 4 not exceeding n)
        mov     %rdi, %rax
        and     $-4, %rax

        # ymm0 = accumulator of squared values, cleared to zero
        vxorpd  %xmm0, %xmm0, %xmm0

        # rcx = i (element index)
        xor     %ecx, %ecx

        # ---- vector loop: process 4 doubles per iteration ----
.Lvec_loop:
        cmp     %rax, %rcx
        jae     .Lreduce
        vmovupd (%rsi,%rcx,8), %ymm1
        vmulpd  %ymm1, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rcx
        jmp     .Lvec_loop

        # ---- reduce the 4 lanes into the low lane of xmm0 ----
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0      # lane0 += lane2, lane1 += lane3
        vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = high lane
        vaddsd  %xmm1, %xmm0, %xmm0      # low lane = full sum of squares

        # ---- scalar loop for the tail (n % 4) remaining elements ----
.Lscalar_loop:
        cmp     %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rcx
        jmp     .Lscalar_loop

.Ldone:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret
        .size   nrm2, .-nrm2
