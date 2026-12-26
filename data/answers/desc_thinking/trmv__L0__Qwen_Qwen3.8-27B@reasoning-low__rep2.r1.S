    .text
    .globl trmv
    .type trmv, @function

trmv:
    mov     r10, rdi          # r10 = n
    mov     r14, rcx          # r14 = y
    mov     r15, rdx          # r15 = x (save base pointer)
    test    r10, r10
    jle     .Ldone

    xor     r8, r8            # r8 = i (outer loop counter)

.Louter:
    # r11 = &L[i * n]
    mov     r9, r8
    imul    r9, r10
    lea     r11, [rsi + r9*8]

    # r13 = &x[0] (dot product always starts at x[0])
    mov     r13, r15

    # count = i + 1
    mov     r12, r8
    inc     r12

    vxorps  ymm0, ymm0, ymm0  # zero accumulator

    # r9 = scalar tail, r12 = AVX iterations
    mov     r9, r12
    and     r9, $3
    shr     r12, $2

.Linner_avx:
    test    r12, r12
    jz      .Linner_scalar
    vmulpd  ymm1, ymm0, [r11]
    vaddpd  ymm0, ymm0, ymm1
    add     r11, $32
    add     r13, $32
    dec     r12
    jmp     .Linner_avx

.Linner_scalar:
    test    r9, r9
    jz      .Linner_done
    vmulsd  xmm1, xmm0, [r11]
    vmulsd  xmm1, xmm1, [r13]
    vaddsd  xmm0, xmm0, xmm1
    add     r11, $8
    add     r13, $8
    dec     r9
    jmp     .Linner_scalar

.Linner_done:
    # Horizontal sum of ymm0: [s0, s1, s2, s3] -> s0+s1+s2+s3
    vmovhpd   xmm1, ymm0
    vaddpd    xmm0, xmm0, xmm1
    vmovhlpd  xmm1, xmm0
    vaddsd    xmm0, xmm0, xmm1

    vmovsd  [r14 + r8*8], xmm0

    inc     r8
    cmp     r8, r10
    jl      .Louter

.Ldone:
    ret

    .size trmv, .-trmv
