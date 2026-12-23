.text
.globl scal
.type scal, @function

scal:
    # System V AMD64 ABI:
    # RDI = n (long)
    # RSI = x (double *)
    # XMM0 = a (double)

    testq   %rdi, %rdi
    jle     .Lend

    # Broadcast scalar 'a' (in xmm0) to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx            # copy n to rcx
    shrq    $2, %rcx              # rcx = n / 4
    jz      .Lscalar_loop

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvector_loop

    # Handle remainder (n % 4)
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lend

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
