    .text
    .p2align 4
    .globl axpy
    .type axpy, @function
axpy:
    # System V ABI: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a into all four lanes of ymm1
    vmovddup  ymm1, xmm0

    # If fewer than 4 elements, skip straight to the scalar remainder
    cmpq      $4, %rdi
    jl        .Lremainder

.Lmain_loop:
    # y[0..3] = a * x[0..3] + y[0..3]
    vmovupd   ymm0, (%rsi)
    vmulpd    ymm0, ymm0, ymm1
    vmovupd   ymm2, (%rdx)
    vaddpd    ymm0, ymm0, ymm2
    vmovupd   (%rdx), ymm0
    addq      $32, %rsi
    addq      $32, %rdx
    subq      $4, %rdi
    cmpq      $4, %rdi
    jge       .Lmain_loop

.Lremainder:
    # 0 – 3 elements left; handle one at a time
    testq     %rdi, %rdi
    je        .Ldone

.Lrem_loop:
    movsd     xmm0, (%rsi)       # x[i]
    mulsd     xmm0, xmm1         # x[i] * a  (low 64 bits of ymm1)
    addsd     xmm0, (%rdx)       # + y[i]
    movsd     (%rdx), xmm0       # y[i] = result
    addq      $8, %rsi
    addq      $8, %rdx
    decq      %rdi
    jnz       .Lrem_loop

.Ldone:
    ret
    .size axpy, .-axpy
