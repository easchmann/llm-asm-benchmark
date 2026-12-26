    .globl trmv
    .type trmv, @function

trmv:
    mov     r8, rdi            # n
    mov     r9, rsi            # L
    mov     r10, rdx           # x
    mov     r11, rcx           # y
    xor     r12, r12           # i = 0

.Louter:
    cmp     r12, r8
    jae     .Ldone

    # r13 = &L[i*n]
    mov     r13, r12
    imul    r13, r8
    lea     r13, [r9 + r13*8]

    # length = i + 1
    lea     r14, [r12 + 1]

    # q = length / 8, rem = length % 8
    mov     r15, r14
    shr     r15, 3
    and     r14, 7

    vxorps  ymm0, ymm0, ymm0
    vxorps  ymm1, ymm1, ymm1

    xor     r16, r16           # byte offset into the row

.Lvinner:
    test    r15, r15
    jz      .Ltail

    vmovupd ymm2, [r13 + r16]
    vmovupd ymm3, [r10 + r16]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2

    vmovupd ymm2, [r13 + r16 + 32]
    vmovupd ymm3, [r10 + r16 + 32]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2

    add     r16, 64
    dec     r15
    jnz     .Lvinner

.Ltail:
    # Combine the two vector accumulators
    vaddpd  ymm0, ymm0, ymm1

    # Horizontal sum of 4 doubles in ymm0
    movdqa      xmm0, ymm0            # [s0, s1]
    vextractf128 xmm1, ymm0, 1       # [s2, s3]
    vaddpd      xmm0, xmm0, xmm1      # [s0+s2, s1+s3]
    vpshufd     xmm1, xmm0, $0x4e    # [s1+s3, s0+s2]
    vaddpd      xmm0, xmm0, xmm1      # [total, total]

    # Scalar tail: r14 remaining elements at byte offset r16
.Ltail_loop:
    test    r14, r14
    jz      .Lstore
    movsd   xmm1, [r13 + r16]
    mulsd   xmm1, [r10 + r16]
    addsd   xmm0, xmm1
    add     r16, 8
    dec     r14
    jmp     .Ltail_loop

.Lstore:
    movsd   [r11 + r12*8], xmm0
    inc     r12
    jmp     .Louter

.Ldone:
    vzeroupper
    ret
