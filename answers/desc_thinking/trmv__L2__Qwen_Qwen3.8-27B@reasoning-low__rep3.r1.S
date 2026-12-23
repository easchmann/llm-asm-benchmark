    .code64
    .text
    .globl trmv
    .type trmv, @function

trmv:
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r8, rdi            # r8  = n
    mov     r9, rsi            # r9  = L
    mov     r10, rdx           # r10 = x
    mov     r11, rcx           # r11 = y
    xor     r12, r12           # r12 = i = 0

.Louter:
    cmp     r12, r8
    jae     .Ldone

    # r13 = &L[i*n]
    mov     r13, r12
    imul    r13, r8
    lea     r13, [r9 + r13*8]

    # r14 = i + 1 (number of active elements in row i)
    lea     r14, [r12 + 1]

    # r15 = (i+1) / 8  (full vector blocks)
    # r14 = (i+1) % 8  (remaining scalar elements)
    mov     r15, r14
    shr     r15, 3
    and     r14, 7

    vxorps  ymm0, ymm0        # ymm0 = 0 (low accumulator)
    vxorps  ymm1, ymm1        # ymm1 = 0 (high accumulator)
    xor     rax, rax           # rax  = byte offset into row

.Lvinner:
    test    r15, r15
    jz      .Ltail

    # First 4 doubles of the 8
    vmovupd [r13 + rax], ymm2
    vmulpd  [r10 + rax], ymm2
    vaddpd  ymm2, ymm0

    # Second 4 doubles of the 8
    vmovupd [r13 + rax + 32], ymm2
    vmulpd  [r10 + rax + 32], ymm2
    vaddpd  ymm2, ymm1

    add     rax, 64
    dec     r15
    jnz     .Lvinner

.Ltail:
    # Combine two accumulators: ymm0 = ymm0 + ymm1
    vaddpd  ymm1, ymm0

    # Horizontal sum of 4 doubles in ymm0
    vextractf128 xmm0, ymm0, 0      # [s0, s1]
    vextractf128 xmm1, ymm0, 1      # [s2, s3]
    vaddpd       xmm1, xmm0         # [s0+s2, s1+s3]
    vpshufd      xmm1, xmm0, $0x32 # [s1+s3, s0+s2]
    vaddpd       xmm1, xmm0         # [total, total]

    # Scalar tail
.Ltail_loop:
    test    r14, r14
    jz      .Lstore
    movsd   [r13 + rax], xmm2
    mulsd   [r10 + rax], xmm2
    addsd   xmm2, xmm0
    add     rax, 8
    dec     r14
    jmp     .Ltail_loop

.Lstore:
    movsd   xmm0, [r11 + r12*8]
    inc     r12
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret

    .size trmv, . - trmv
    .section .note.GNU-stack,"",@progbits
