    .globl axpy
    .type  axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a (lower 64 bits of xmm0) to all 4 lanes of ymm1
    vpbroadcastq xmm0, ymm1

    # Set up working registers
    mov     rsi, rcx          # rcx = x pointer
    mov     rdx, r8           # r8  = y pointer

    # Compute loop counts
    mov     rdi, rax          # rax = n/16 (main loop count)
    shr     rax, 4
    mov     rdi, r10          # r10 = (n/4) % 4 (mid loop count)
    shr     r10, 2
    and     r10, 3
    and     rdi, 3            # rdi = n%4 (scalar loop count)

    # Main loop: process 16 doubles per iteration
.Lmain_loop:
    test    rax, rax
    jz      .Lmid_start

    vmulpd  (rcx), ymm1, ymm2
    vaddpd  (r8), ymm2, ymm2
    vmovupd ymm2, (r8)

    vmulpd  32(rcx), ymm1, ymm3
    vaddpd  32(r8), ymm3, ymm3
    vmovupd ymm3, 32(r8)

    vmulpd  64(rcx), ymm1, ymm4
    vaddpd  64(r8), ymm4, ymm4
    vmovupd ymm4, 64(r8)

    vmulpd  96(rcx), ymm1, ymm5
    vaddpd  96(r8), ymm5, ymm5
    vmovupd ymm5, 96(r8)

    add     rcx, 128
    add     r8, 128
    dec     rax
    jmp     .Lmain_loop

.Lmid_start:
    # Mid loop: process 4 doubles per iteration
.Lmid_loop:
    test    r10, r10
    jz      .Lscalar_start

    vmulpd  (rcx), ymm1, ymm2
    vaddpd  (r8), ymm2, ymm2
    vmovupd ymm2, (r8)

    add     rcx, 32
    add     r8, 32
    dec     r10
    jmp     .Lmid_loop

.Lscalar_start:
    # Scalar loop: process 1 double per iteration
    test    rdi, rdi
    jz      .Ldone

.Lscalar_loop:
    vmulsd  (rcx), xmm0, xmm3
    vaddsd  (r8), xmm3, xmm3
    vmovsd  xmm3, (r8)

    add     rcx, 8
    add     r8, 8
    dec     rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
