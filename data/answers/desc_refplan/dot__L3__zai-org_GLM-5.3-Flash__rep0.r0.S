# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# Uses AVX (256-bit), no FMA, no AVX-512. Only caller-saved registers.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # rax = n & -4   (largest multiple of 4 <= n)
    mov     %rdi, %rax
    and     $-4, %rax

    # ymm0 = vector accumulator (4 partial sums), ymm1 = temp
    vxorpd  %ymm0, %ymm0, %ymm0

    # rcx = element index i
    xor     %ecx, %ecx

    # Skip vector loop if there are no full groups of 4
    cmp     %rax, %rcx
    jae     .Lreduce

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1          # x[i..i+3] (unaligned ok)
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   # * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0           # acc += product
    add     $4, %rcx
    cmp     %rax, %rcx
    jb      .Lvec_loop

.Lreduce:
    # Fold the four lanes down to a single scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1         # xmm1 = upper two lanes
    vaddpd  %xmm1, %xmm0, %xmm0           # xmm0 = [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1         # xmm1 = high lane (s1+s3)
    vaddsd  %xmm1, %xmm0, %xmm0           # xmm0 = total (low lane)

.Lscalar_tail:
    # Handle the remaining n mod 4 elements
    cmp     %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1          # x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1   # * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0           # acc += product
    inc     %rcx
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper                            # cleared upper lanes, xmm0 intact
    ret
    .size   dot, .-dot
