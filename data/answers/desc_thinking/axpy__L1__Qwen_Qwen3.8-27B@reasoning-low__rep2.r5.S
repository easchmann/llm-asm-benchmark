    .text
    .globl axpy
    .type axpy, @function

axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y
    vpermilpd $0, %xmm0, %xmm1            # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %xmm1, %ymm0   # ymm0 = [a, a, a, a]
    mov     %rsi, %r8                     # r8 = x
    mov     %rdx, %r9                     # r9 = y
    mov     %rdi, %rcx                    # rcx = n

    # If n < 4, skip to scalar-only path
    cmp     $4, %rcx
    jl      .Lscalar_only

    # Main loop: 4 doubles per iteration
    shr     $2, %rcx                      # rcx = n / 4

.Lmain_loop:
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r9), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Lmain_loop

    # Handle remainder: n % 4 elements
    mov     %rdi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Lremainder:
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Lremainder

.Ldone:
    vzeroupper
    ret

.Lscalar_only:
    # rcx = n (1 to 3)
.Lscalar_loop:
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Lscalar_loop

    vzeroupper
    ret

    .size axpy, .-axpy
