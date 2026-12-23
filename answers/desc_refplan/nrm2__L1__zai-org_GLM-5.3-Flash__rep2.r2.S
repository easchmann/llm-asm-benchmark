    .text
    .globl nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
# System V: n in %rdi, x in %rsi, result in xmm0.
# Uses: %rax (n rounded down to multiple of 4), %rcx (index i)
#       %ymm0 (vector accumulator), xmm0/xmm1 (temps) -- all caller-saved.

nrm2:
    # vector accumulator = 0
    vpxor           %ymm0, %ymm0, %ymm0

    # rax = n & -4   (number of elements handled by the vector loop)
    movq            %rdi, %rax
    andq            $-4, %rax

    # rcx = i = 0
    xorl            %ecx, %ecx
    jmp             .Lcheckvec

.Lvecloop:
    # load x[i..i+3] (unaligned ok), square them, accumulate
    vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm1, %ymm1, %ymm1
    vaddpd          %ymm1, %ymm0, %ymm0
    addq            $4, %rcx

.Lcheckvec:
    cmpq            %rax, %rcx
    jb              .Lvecloop

    # horizontal reduction of the 4 vector lanes into the low lane of xmm0.
    # After vextractf128 + vaddpd:  xmm0 = [a0+a2, a1+a3].
    # One vhaddpd then puts (a0+a2)+(a1+a3) into BOTH lanes,
    # so a single instruction completes the reduction.
    vextractf128    $1, %ymm0, %xmm1
    vaddpd          %xmm1, %xmm0, %xmm0
    vhaddpd         %xmm0, %xmm0, %xmm0     # low lane = total sum of squares

    # scalar tail: while i < n
    .p2align 4
.Ltailloop:
    cmpq            %rdi, %rcx
    jae             .Ldone
    vmovsd          (%rsi,%rcx,8), %xmm1
    vmulpd          %xmm1, %xmm1, %xmm1
    vaddsd          %xmm1, %xmm0, %xmm0
    incq            %rcx
    jmp             .Ltailloop

.Ldone:
    # sqrt of the total in the low lane
    vsqrtsd         %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, . - nrm2
