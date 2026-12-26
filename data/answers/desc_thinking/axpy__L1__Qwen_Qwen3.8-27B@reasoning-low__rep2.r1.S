    .text
    .globl axpy
    .type axpy, @function

axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
    # Caller-saved registers we use: rax, rcx, rbx, rdx, xmm0-xmm2, ymm0-ymm2

    movsd   %xmm0, %xmm1        # xmm1 = a (scalar copy)
    mov     %rsi, %rax          # rax = x
    mov     %rdx, %rbx          # rbx = y
    mov     %rdi, %rcx          # rcx = n

    # If n < 4, skip to scalar-only path
    cmp     $4, %rcx
    jl      .Lscalar_only

    # Broadcast a into a 256-bit register
    vpbroadcastsd %xmm1, %xmm0       # broadcast to 128-bit
    vinserti128 $1, %xmm0, %xmm0, %ymm0  # duplicate to upper 128 bits

    # Main loop: 4 doubles per iteration
    shr     $2, %rcx            # rcx = n / 4

.Lmain_loop:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rbx), %ymm1, %ymm1
    vmovupd %ymm1, (%rbx)
    add     $32, %rax
    add     $32, %rbx
    dec     %rcx
    jnz     .Lmain_loop

    # Handle remainder: n % 4 elements (0, 1, 2, or 3)
    mov     %rdi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Lremainder:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)
    add     $8, %rax
    add     $8, %rbx
    dec     %rcx
    jnz     .Lremainder

.Ldone:
    vzeroupper
    ret

.Lscalar_only:
    # rcx = n (1 to 3)
.Lscalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)
    add     $8, %rax
    add     $8, %rbx
    dec     %rcx
    jnz     .Lscalar_loop

    vzeroupper
    ret

    .size axpy, .-axpy
