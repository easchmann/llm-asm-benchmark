    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
dot:
    # r9 = remainder (n & 7), rcx = number of 8-double blocks
    mov     %rdi, %r9
    mov     %r9, %rcx
    shr     $3, %rcx
    and     $7, %r9

    # vector accumulators
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    test    %rcx, %rcx
    je      .Lmainlane

    # Vector loop: 8 doubles per iteration, two independent accumulators
.Lvec:
    vmovupd    (%rsi), %ymm0
    vmovupd    (%rdx), %ymm1
    vmovupd    32(%rsi), %ymm2
    vmovupd    32(%rdx), %ymm5
    vmulpd     %ymm1, %ymm0, %ymm0
    vmulpd     %ymm5, %ymm2, %ymm2
    vaddpd     %ymm0, %ymm3, %ymm3
    vaddpd     %ymm2, %ymm4, %ymm4
    add        $64, %rsi
    add        $64, %rdx
    sub        $1, %rcx
    jne        .Lvec

    # horizontal sum of the two accumulators -> low lane of xmm0
    vaddpd        %ymm3, %ymm4, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0
    vhaddpd       %xmm0, %xmm0, %xmm0
    jmp           .Ltail

.Lmainlane:
    # no full blocks: vector sum contributes 0.0
    vxorpd  %xmm0, %xmm0, %xmm0

.Ltail:
    # scalar remainder loop (up to 7 elements), accumulated into xmm0 low lane
    test    %r9, %r9
    je      .Ldone
.Ltailloop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %r9
    jne     .Ltailloop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
