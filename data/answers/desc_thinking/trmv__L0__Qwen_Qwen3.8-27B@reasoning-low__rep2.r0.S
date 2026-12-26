    .text
    .globl trmv
    .type trmv, @function

trmv:
    mov     r10, rdi          ; r10 = n
    mov     r14, rcx          ; r14 = y
    test    r10, r10
    jle     .Ldone

    xor     r8, r8            ; r8 = i (row index)

.Louter:
    ; Compute pointer to start of row i in L: L + i*n
    mov     r9, r8
    imul    r9, r10           ; r9 = i * n
    lea     r11, [rsi + r9*8] ; r11 = &L[i*n]

    ; Number of elements in this row's dot product = i + 1
    mov     r12, r8
    inc     r12               ; r12 = i + 1

    vxorps  ymm0, ymm0, ymm0  ; zero accumulator

    ; Split into 4-at-a-time AVX part and scalar remainder
    mov     r13, r12
    and     r13, 3            ; r13 = (i+1) % 4  (scalar tail)
    shr     r12, 2            ; r12 = (i+1) / 4  (AVX iterations)

.Linner_avx:
    test    r12, r12
    jz      .Linner_scalar
    vmulpd  ymm1, ymm0, [r11] ; ymm1 = ymm0 * L_row[4k..4k+3]
    vaddpd  ymm0, ymm0, ymm1  ; accumulate
    add     r11, 32           ; advance L row pointer
    add     rdx, 32           ; advance x pointer
    dec     r12
    jmp     .Linner_avx

.Linner_scalar:
    test    r13, r13
    jz      .Linner_done
    vmulsd  xmm1, xmm0, [r11] ; xmm1 = acc_low * L_row[j]
    vmulsd  xmm1, xmm1, [rdx] ; xmm1 = L_row[j] * x[j]
    vaddsd  xmm0, xmm0, xmm1  ; acc_low += product
    add     r11, 8
    add     rdx, 8
    dec     r13
    jmp     .Linner_scalar

.Linner_done:
    ; Horizontal sum: ymm0 = [s0, s1, s2, s3] -> s0+s1+s2+s3
    vmovhpd   xmm1, ymm0        ; xmm1 = [s2, s3]
    vaddpd    xmm0, xmm0, xmm1  ; xmm0 = [s0+s2, s1+s3]
    vmovhlpd  xmm1, xmm0        ; xmm1[0] = s1+s3
    vaddsd    xmm0, xmm0, xmm1  ; xmm0[0] = s0+s1+s2+s3

    vmovsd  [r14 + r8*8], xmm0  ; y[i] = result

    inc     r8
    cmp     r8, r10
    jl      .Louter

.Ldone:
    ret

    .size trmv, .-trmv
