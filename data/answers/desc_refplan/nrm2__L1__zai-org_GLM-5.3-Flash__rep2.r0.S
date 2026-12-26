    .text
    .globl nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x, result in xmm0
# Uses: rax (n rounded down to multiple of 4), rcx (index i)
#       ymm0 (vector accumulator), xmm0/xmm1 (temps) -- all caller-saved.

nrm2:
    # s = 0 in the vector accumulator
    vpxor           ymm0, ymm0, ymm0

    # rax = n & -4   (number of elements handled by the vector loop)
    mov             rax, rdi
    and             rax, -4

    # rcx = i = 0
    xor             ecx, ecx
    jmp             .Lcheckvec

.Lvecloop:
    # load x[i..i+3] (unaligned ok), square them, accumulate
    vmovupd         ymm1, [rsi + 8*rcx]
    vmulpd          ymm1, ymm1, ymm1
    vaddpd          ymm0, ymm0, ymm1
    add             rcx, 4

.Lcheckvec:
    cmp             rcx, rax
    jb              .Lvecloop

    # horizontal reduction of the 4 vector lanes into low lane of xmm0
    vextractf128    xmm1, ymm0, 1
    vaddpd          xmm0, xmm0, xmm1        # lanes: [a0+a2, a1+a3]
    vhaddpd         xmm0, xmm0, xmm0        # lanes: [a0+a1+a2+a3, ...] (first stage)
    vhaddpd         xmm0, xmm0, xmm0        # low lane = total sum of squares

    # scalar tail: while i < n
    .p2align 4
.Ltailloop:
    cmp             rcx, rdi
    jae             .Ldone
    vmovsd          xmm1, [rsi + 8*rcx]
    vmulpd          xmm1, xmm1, xmm1
    vaddsd          xmm0, xmm0, xmm1
    inc             rcx
    jmp             .Ltailloop

.Ldone:
    vsqrtsd         xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size   nrm2, . - nrm2
