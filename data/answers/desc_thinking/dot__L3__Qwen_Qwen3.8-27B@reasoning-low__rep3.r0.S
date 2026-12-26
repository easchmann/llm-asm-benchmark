    .globl dot
    .text
    .p2align 4

dot:
    mov     r8, rdi              # r8 = n
    # rsi = x, rdx = y

    # Zero 256-bit accumulators
    vpxor   ymm0, ymm0, ymm0
    vpxor   ymm1, ymm1, ymm1
    vpxor   ymm2, ymm2, ymm2
    vpxor   ymm3, ymm3, ymm3

    # Main loop: process 16 doubles per iteration
    mov     r9, r8
    and     r9, ~$15             # r9 = n & ~15

    xor     r10, r10             # r10 = element index

.Lmain_loop:
    vmovupd ymm4, 0(%rsi, r10, 8)
    vmulpd  ymm4, 0(%rdx, r10, 8)
    vaddpd  ymm0, ymm4, ymm0

    vmovupd ymm4, 8(%rsi, r10, 8)
    vmulpd  ymm4, 8(%rdx, r10, 8)
    vaddpd  ymm1, ymm4, ymm1

    vmovupd ymm4, 16(%rsi, r10, 8)
    vmulpd  ymm4, 16(%rdx, r10, 8)
    vaddpd  ymm2, ymm4, ymm2

    vmovupd ymm4, 24(%rsi, r10, 8)
    vmulpd  ymm4, 24(%rdx, r10, 8)
    vaddpd  ymm3, ymm4, ymm3

    add     r10, $16
    cmp     r10, r9
    jb      .Lmain_loop

    # Reduce 4 accumulators into one
    vaddpd  ymm0, ymm1, ymm0
    vaddpd  ymm2, ymm3, ymm2
    vaddpd  ymm0, ymm2, ymm0
    vextractf128 xmm4, ymm0, 1
    vaddpd   xmm0, xmm4, xmm0
    movhlps  xmm4, xmm0
    addpd    xmm0, xmm4

    # Scalar remainder loop (0 to 15 elements)
.Lremainder:
    cmp     r10, r8
    je      .Ldone
    movsd   xmm5, (%rsi, r10, 8)
    mulsd   xmm5, (%rdx, r10, 8)
    addsd   xmm0, xmm5
    inc     r10
    jmp     .Lremainder

.Ldone:
    ret
