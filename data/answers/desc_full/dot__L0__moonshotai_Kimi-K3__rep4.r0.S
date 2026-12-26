    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns sum in xmm0

dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = {0,0,0,0}
    xorl    %eax, %eax              # i = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx                # number of full 4-element blocks
    jz      .Lhsum                  # none: n < 4

    .p2align 4
.Lvec:
    vmovupd (%rsi,%rax,8), %ymm1    # load x[i..i+3]
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1   # x[i]*y[i] lane-wise
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rax
    decq    %rcx
    jnz     .Lvec

.Lhsum:
    # horizontal sum of ymm0 into xmm0 (low element)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # pairwise: low+high lanes
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = xmm0[0] + xmm0[1]

    # scalar tail: handles remaining n % 4 elements (n >= 1)
.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper                      # avoid AVX/SSE transition penalty
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
