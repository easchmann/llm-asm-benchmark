.globl axpy
.type axpy, @function
.text

axpy:
    # %rdi = n
    # %xmm0 = a
    # %rsi  = x
    # %rdx  = y

    # Broadcast scalar a into a YMM register for vector use.
    # The lower 64 bits (xmm1) will also hold a for scalar tail processing.
    vbroadcastsd  %xmm0, %ymm1

    # If n < 4, skip directly to the scalar tail
    cmpq    $4, %rdi
    jl      .Ltail

    # Main loop: process 4 doubles (32 bytes) per iteration
.Lloop:
    vmovupd   (%rsi), %ymm0          # ymm0 = x[i..i+3]
    vmulpd    %ymm1, %ymm0, %ymm0   # ymm0 = a * x[i..i+3]
    vaddpd    (%rdx), %ymm0, %ymm0   # ymm0 = a*x[i..i+3] + y[i..i+3]
    vmovupd   %ymm0, (%rdx)          # y[i..i+3] = result
    addq      $32, %rsi
    addq      $32, %rdx
    subq      $4, %rdi
    jge       .Lloop

    # Tail: process remaining 0..3 elements with scalar SSE2
.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   (%rdx), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
