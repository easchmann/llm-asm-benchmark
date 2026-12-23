# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.

    .text
    .globl dot
dot:
    # rax = n & -4  (largest multiple of 4 <= n)
    mov     rax, rdi
    and     rax, -4

    # 4-lane vector accumulator
    vpxor   ymm0, ymm0, ymm0

    # rcx = element index i
    xor     ecx, ecx

.Lvec_loop:
    cmp     rcx, rax
    jae     .Lreduce
    vmovupd ymm1, [rsi + rcx*8]
    vmulpd  ymm1, ymm1, [rdx + rcx*8]     # VEX-encoded: unaligned OK
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 4
    jmp     .Lvec_loop

.Lreduce:
    # fold the upper 128 bits into the lower 128 bits
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    # horizontal add: xmm0[63:0] = xmm0[127:64] + xmm0[63:0]
    vhaddpd xmm0, xmm0, xmm0

.Lscalar_loop:
    # remaining n mod 4 elements, resuming at index rcx (= n & -4)
    cmp     rcx, rdi
    jae     .Ldone
    vmovsd  xmm1, [rsi + rcx*8]
    vmulsd  xmm1, xmm1, [rdx + rcx*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
