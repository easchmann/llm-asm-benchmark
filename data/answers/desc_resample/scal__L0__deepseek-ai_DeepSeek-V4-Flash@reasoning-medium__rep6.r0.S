    .text
    .globl scal
    .type scal, @function
scal:
    // void scal(long n, double a, double *x)
    // rdi = n, xmm0 = a, rdx = x

    testq   %rdi, %rdi
    jz      .Ldone          // n <= 0, exit

    // Broadcast a to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    movq    %rdx, %rsi      // rsi = x (pointer)
    movq    %rdi, %rcx      // rcx = n (remaining count)

.Lvector_loop:
    // If at least 4 doubles remain, process a 256‑bit chunk
    cmpq    $4, %rcx
    jl      .Lscalar_remainder

    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi       // advance by 4 doubles
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_remainder:
    // Handle remaining 0–3 doubles
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1    // xmm0 low 64 bits still contain a
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper              // Clean up AVX state (optional but recommended)
    ret
    .size scal, .-scal
