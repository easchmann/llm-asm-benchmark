    .text
    .globl axpy
    .type  axpy, @function
    .code64

axpy:
    # rdi  = n (long)
    # xmm0 = a (double)
    # rsi  = x (const double *)
    # rdx  = y (double *)

    # Broadcast scalar a into all 4 lanes of ymm0
    vmovddup  ymm0, xmm0

    # Decompose n: r8 = n/4, rdi = n%4
    mov     r8, rdi
    shr     r8, $2
    and     rdi, $3

    # Main loop: 4 doubles per iteration
    neg     r8
.Lmain_loop:
    vmovupd ymm1, (rsi)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd ymm2, (rdx)
    vaddpd  ymm2, ymm2, ymm1
    vmovupd (rdx), ymm2
    add     rsi, $32
    add     rdx, $32
    inc     r8
    jnz     .Lmain_loop

    # Tail: handle remaining 0-3 elements
    test    rdi, rdi
    je      .Ldone
.Ltail:
    vmovsd  xmm1, (rsi)
    vmulsd  xmm1, xmm1, xmm0
    vmovsd  xmm2, (rdx)
    vaddsd  xmm2, xmm2, xmm1
    vmovsd  (rdx), xmm2
    add     rsi, $8
    add     rdx, $8
    dec     rdi
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
