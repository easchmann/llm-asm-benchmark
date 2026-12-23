    .text
    .globl dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns in xmm0
dot:
    # zero vector accumulator: vxorpd zeroes all 256 bits
    vxorpd      %xmm0, %xmm0, %xmm0
    vxorpd      %xmm1, %xmm1, %xmm1

.Lloop8:
    cmp         $8, %rdi
    jb          .Lless8
    vmovupd     (%rsi), %ymm2
    vmovupd     32(%rsi), %ymm3
    vmulpd      (%rdx), %ymm2, %ymm2
    vmulpd      32(%rdx), %ymm3, %ymm3
    vaddpd      %ymm2, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm1, %ymm1
    add         $64, %rsi
    add         $64, %rdx
    sub         $8, %rdi
    jmp         .Lloop8

.Lless8:
    vaddpd      %ymm1, %ymm0, %ymm0

    # handle remaining 4-lane blocks
    cmp         $4, %rdi
    jb          .Ltail
    vmovupd     (%rsi), %ymm2
    vmulpd      (%rdx), %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0
    add         $32, %rsi
    add         $32, %rdx
    sub         $4, %rdi

.Ltail:
    vxorpd      %xmm2, %xmm2, %xmm2     # scratch (low lane unused until loop)

.Ltail_loop:
    test        %rdi, %rdi
    je          .Lreduce
    vmovsd      (%rsi), %xmm2
    vmulsd      (%rdx), %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0
    add         $8, %rsi
    add         $8, %rdx
    dec         %rdi
    jmp         .Ltail_loop

.Lreduce:
    # horizontal reduction of xmm0: lane1 + lane0, then high half into low
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1     # xmm1 = lane1 of xmm0
    vaddsd      %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
