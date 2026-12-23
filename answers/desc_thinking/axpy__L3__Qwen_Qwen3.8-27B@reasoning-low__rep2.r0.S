    .globl axpy
    .type  axpy, @function

axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x (const double *)
    # rdx = y (double *)

    # Broadcast scalar a into all 4 lanes of a 256-bit register
    vbroadcastsd  ymm0, xmm0

    # Decompose n into (n/4) full 4-element blocks and (n%4) remainder
    mov     r8, rdi
    shr     r8, $2          # r8 = n / 4
    and     rdi, $3         # rdi = n % 4

    # Main loop: 4 doubles per iteration using 256-bit AVX
    neg     r8
.Lmain_loop:
    vmovupd ymm1, 0(rsi)
    vmulpd  ymm1, ymm0
    vmovupd ymm2, 0(rdx)
    vaddpd  ymm2, ymm1
    vmovupd 0(rdx), ymm2
    add     rsi, $32
    add     rdx, $32
    inc     r8
    jnz     .Lmain_loop

    # Tail: handle the remaining 0–3 elements with scalar SSE/AVX
    test    rdi, rdi
    je      .Ldone
.Ltail:
    vmovsd  xmm1, 0(rsi)
    vmulsd  xmm1, xmm0
    vmovsd  xmm2, 0(rdx)
    vaddsd  xmm2, xmm1
    vmovsd  0(rdx), xmm2
    add     rsi, $8
    add     rdx, $8
    dec     rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
