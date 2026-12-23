.globl axpy
.type axpy, @function

axpy:
    # System V ABI:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #   %rdx = y

    # Broadcast scalar a into both 64-bit lanes of xmm0
    shufpd  $0x50, %xmm0, %xmm0
    # Broadcast scalar a into all 4 lanes of ymm1
    vinsertf128 $1, %xmm0, %xmm0, %ymm1

    # Save n mod 4 in r10, then divide n by 4 for the main loop
    mov     %rdi, %r10
    and     $3, %r10
    shr     $2, %rdi

    # Main loop: process 4 doubles per iteration using AVX (256-bit)
    test    %rdi, %rdi
    jz      .Lremainder

.Lloop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rdi
    jne     .Lloop

.Lremainder:
    # Handle up to 3 remaining elements
    # If 2 or 3 remain, process a pair with SSE first
    cmp     $2, %r10
    jb      .Lscalar
    vmovupd (%rsi), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vmovupd (%rdx), %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    vmovupd %xmm3, (%rdx)
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %r10

    # If 1 remains, process it scalar
.Lscalar:
    test    %r10, %r10
    jz      .Ldone
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
