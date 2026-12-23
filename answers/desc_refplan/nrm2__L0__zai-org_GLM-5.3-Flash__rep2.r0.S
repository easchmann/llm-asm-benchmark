# double nrm2(long n, const double *x)   n in rdi, x in rsi, result in xmm0

.text
.globl nrm2
.type nrm2, @function
nrm2:
    vpxor  ymm0, ymm0, ymm0         # clear full 256-bit accumulator
    mov    rax, rdi
    and    rax, -4                  # rax = n & -4 (largest multiple of 4 <= n)
    xor    ecx, ecx                 # i = 0
    cmp    rcx, rax
    jae    .Lreduce

.Lvec:
    vmovupd ymm1, [rsi + rcx*8]     # x[i..i+3], unaligned
    vmulpd  ymm1, ymm1, ymm1        # squares
    vaddpd  ymm0, ymm0, ymm1        # accumulate
    add     rcx, 4
    cmp     rcx, rax
    jb      .Lvec

.Lreduce:
    vextractf128 xmm1, ymm0, 1      # upper 128 bits -> xmm1
    vaddpd   xmm0, xmm0, xmm1       # lanes (0+2) and (1+3)
    movhlps  xmm1, xmm0             # lane 1 -> low lane of xmm1
    addsd    xmm0, xmm1             # sum of all four lanes in lane 0

.Lscalar:
    cmp    rcx, rdi                 # while i < n
    jae    .Ldone
    vmovsd xmm1, [rsi + rcx*8]      # x[i]
    vmulsd xmm1, xmm1, xmm1         # square
    vaddsd xmm0, xmm0, xmm1         # accumulate
    inc    rcx
    jmp    .Lscalar

.Ldone:
    sqrtsd  xmm0, xmm0              # sqrt of the sum
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
