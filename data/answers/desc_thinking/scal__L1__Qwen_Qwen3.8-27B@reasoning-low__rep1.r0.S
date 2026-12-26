    .globl scal

scal:
    # rdi = n, xmm0 = a, rsi = x
    movq    %rdi, %r8          # r8 = n
    vmovddup %xmm0, %ymm0     # ymm0 = [a, a, a, a] (broadcast to 256 bits)

    # Split n into (n/4) full iterations and (n%4) tail
    movq    %r8, %r9
    shrq    $2, %r9            # r9 = n / 4
    andq    $3, %r8            # r8 = n % 4

    # Main loop: process 4 doubles per iteration
    jz      .Ltail

.Lloop:
    vmulpd  %ymm0, (%rsi), %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %r9
    jnz     .Lloop

.Ltail:
    # Handle remaining 0-3 elements scalar
    jz      .Ldone

.Ltail_loop:
    mulsd   %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
