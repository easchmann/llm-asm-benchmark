.globl nrm2
.type nrm2, @function
.text
nrm2:
    mov     rax, rdi              # rax = n
    vxorpd  xmm0, xmm0, xmm0     # accumulator 0
    vxorpd  xmm1, xmm1, xmm1     # accumulator 1

    cmp     rax, 4
    jb      .Ltail

.Lmain:
    vmovupd xmm2, [rsi]
    vmovupd xmm3, [rsi + 16]
    vmulpd  xmm2, xmm2, xmm2
    vmulpd  xmm3, xmm3, xmm3
    vaddpd  xmm0, xmm0, xmm2
    vaddpd  xmm1, xmm1, xmm3
    add     rsi, 32
    sub     rax, 4
    cmp     rax, 4
    jae     .Lmain

.Ltail:
    test    rax, rax
    jz      .Lcombine

    vmovsd  xmm2, [rsi]
    vmulsd  xmm2, xmm2, xmm2
    addsd   xmm0, xmm0, xmm2
    dec     rax
    jz      .Lcombine

    vmovsd  xmm2, [rsi + 8]
    vmulsd  xmm2, xmm2, xmm2
    addsd   xmm0, xmm0, xmm2
    dec     rax
    jz      .Lcombine

    vmovsd  xmm2, [rsi + 16]
    vmulsd  xmm2, xmm2, xmm2
    addsd   xmm0, xmm0, xmm2

.Lcombine:
    vaddpd    xmm0, xmm0, xmm1
    vshufpd   xmm1, xmm0, xmm0, 1
    vaddpd    xmm0, xmm0, xmm1
    vsqrtsd   xmm0, xmm0, xmm0
    ret

.size nrm2, .-nrm2
