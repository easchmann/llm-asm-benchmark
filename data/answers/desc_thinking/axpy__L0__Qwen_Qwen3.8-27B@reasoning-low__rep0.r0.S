    .globl axpy
    .type  axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a into all 4 lanes of ymm1
    vpbroadcastq  ymm1, xmm0

    # Set up working registers
    mov     rax, rdi          # rax = n
    mov     rcx, rsi          # rcx = x pointer
    mov     r8,  rdx          # r8  = y pointer

    # Split n into groups of 4 and remainder
    shr     rax, 2            # rax = n / 4  (number of 4-element groups)
    and     rdi, 3            # rdi = n % 4  (scalar remainder)

    # Unroll main loop by 4 (16 doubles per iteration)
    mov     rbx, rax
    and     rbx, 3            # rbx = (n/4) % 4  (groups for middle section)
    shr     rax, 2            # rax = (n/4) / 4  = n/16  (main loop iterations)

.Lmain_loop:
    test    rax, rax
    jz      .Lmid_start

    vmulpd  ymm2,  (rcx), ymm1
    vaddpd  ymm2,  (r8),  ymm2
    vmovupd (r8),  ymm2

    vmulpd  ymm3,  32(rcx), ymm1
    vaddpd  ymm3,  32(r8),  ymm3
    vmovupd  32(r8),  ymm3

    vmulpd  ymm4,  64(rcx), ymm1
    vaddpd  ymm4,  64(r8),  ymm4
    vmovupd  64(r8),  ymm4

    vmulpd  ymm5,  96(rcx), ymm1
    vaddpd  ymm5,  96(r8),  ymm5
    vmovupd  96(r8),  ymm5

    add     rcx, 128
    add     r8,  128
    dec     rax
    jmp     .Lmain_loop

.Lmid_start:
    # Process remaining 0-3 groups of 4
.Lmid_loop:
    test    rbx, rbx
    jz      .Lscalar_start

    vmulpd  ymm2,  (rcx), ymm1
    vaddpd  ymm2,  (r8),  ymm2
    vmovupd (r8),  ymm2

    add     rcx, 32
    add     r8,  32
    dec     rbx
    jmp     .Lmid_loop

.Lscalar_start:
    # Process remaining 0-3 elements scalar
    test    rdi, rdi
    jz      .Ldone

.Lscalar_loop:
    vmulsd  xmm3,  (rcx), xmm0
    vaddsd  xmm3,  (r8),  xmm3
    vmovsd  (r8),  xmm3

    add     rcx, 8
    add     r8,  8
    dec     rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
