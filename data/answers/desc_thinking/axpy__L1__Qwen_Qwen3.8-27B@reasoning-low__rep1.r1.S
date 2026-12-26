    .intel64
    .text
    .globl axpy
    .type axpy, @function
    .size axpy, . - axpy

axpy:
    # Inputs (System V ABI):
    #   rdi  = n
    #   xmm0 = a
    #   rsi  = x (const double *)
    #   rdx  = y (double *)

    # Save n for tail computation
    mov     r8, rdi

    # Broadcast a into all four lanes of ymm0
    vmovddup ymm0, xmm0        # ymm0 = [a, a, a, a]

    # Main loop: process 4 doubles per iteration
    and     rdi, -4             # rdi = n & ~3 (element count, multiple of 4)
    shr     rdi, 2             # rdi = iteration count

.Lmain_loop:
    vmovupd ymm1, (rsi)         # ymm1 = x[0..3]
    vmulpd  ymm1, ymm1, ymm0   # ymm1 = a * x[0..3]
    vmovupd ymm2, (rdx)         # ymm2 = y[0..3]
    vaddpd  ymm2, ymm2, ymm1   # ymm2 = y + a*x
    vmovupd (rdx), ymm2         # y[0..3] = result
    add     rsi, 32
    add     rdx, 32
    dec     rdi
    jnz     .Lmain_loop

    # Tail: handle remaining (n & 3) elements with scalar ops
    and     r9, r8, 3
    test    r9, r9
    jz      .Ldone

.Ltail_loop:
    movsd   xmm1, (rsi)         # xmm1 = x[i]
    mulsd   xmm1, xmm0          # xmm1 = a * x[i]
    addsd   xmm1, (rdx)         # xmm1 = a * x[i] + y[i]
    movsd   (rdx), xmm1         # y[i] = result
    add     rsi, 8
    add     rdx, 8
    dec     r9
    jnz     .Ltail_loop

.Ldone:
    ret
