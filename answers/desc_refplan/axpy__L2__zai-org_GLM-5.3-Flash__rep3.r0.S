# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx
# GNU assembler, AT&T syntax, Linux

    .text
    .globl axpy
axpy:
    # rax = n & ~3  (n rounded down to a multiple of 4: end of vector part)
    mov     rax, rdi
    and     rax, -4

    # broadcast a into all four lanes of ymm0
    # (low lane keeps a, available for the scalar tail via xmm0)
    vbroadcastsd ymm0, xmm0

    xor     rcx, rcx                # i = 0

.Lvector_loop:
    cmp     rcx, rax
    jae     .Lscalar_start          # pre-test: skip if no full vectors
    vmulpd  ymm1, ymm0, [rsi + 8*rcx]   # ymm1 = a * x[i..i+3]
    vaddpd  ymm1, ymm1, [rdx + 8*rcx]   # ymm1 += y[i..i+3]
    vmovupd [rdx + 8*rcx], ymm1         # store back (unaligned OK)
    add     rcx, 4
    jmp     .Lvector_loop

.Lscalar_start:
.Lscalar_loop:
    cmp     rcx, rdi
    jae     .Ldone                  # pre-test: skip if no remainder
    vmulsd  xmm1, xmm0, [rsi + 8*rcx]   # xmm1 = a * x[i] (VEX scalar)
    vaddsd  xmm1, xmm1, [rdx + 8*rcx]   # xmm1 += y[i]
    vmovsd  [rdx + 8*rcx], xmm1         # y[i] = result
    inc     rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
