    .text
    .code 64
    .globl axpy
    .type axpy, @function

axpy:
    # System V ABI:
    #   rdi  = n
    #   xmm0 = a (double)
    #   rsi  = x (const double *)
    #   rdx  = y (double *)

    # Broadcast scalar a into all four lanes of ymm1
    vbroadcastsd ymm1, xmm0

    # Split n into full groups of 4 and a remainder (0-3)
    mov     rcx, rdi
    and     rcx, $3
    shr     rdi, 2

    # Main loop: process 4 doubles per iteration (256-bit AVX)
    test    rdi, rdi
    jz      .Ltail

.Lmain:
    vmovupd ymm0, (rsi)
    vmulpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, (rdx)
    vmovupd (rdx), ymm0
    add     rsi, $32
    add     rdx, $32
    dec     rdi
    jnz     .Lmain

    # Tail: process remaining 1-3 doubles (scalar SSE)
.Ltail:
    test    rcx, rcx
    jz      .Ldone

.Ltail_loop:
    vmulsd  xmm0, xmm1, (rsi)
    vaddsd  xmm0, xmm0, (rdx)
    vmovsd  (rdx), xmm0
    add     rsi, $8
    add     rdx, $8
    dec     rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
