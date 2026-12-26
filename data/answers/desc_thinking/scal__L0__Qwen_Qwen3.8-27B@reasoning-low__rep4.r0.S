.globl scal

scal:
    # rdi = n, xmm0 = a, rsi = x

    movq    %rdi, %rcx              # rcx = n (saved)
    vbroadcastsd %xmm0, %ymm0      # ymm0 = broadcast(a) to 4 lanes

    # Main loop: 4 doubles per iteration
    movq    %rcx, %rax
    shrq    $2, %rax                # rax = n / 4

.Lmain_loop:
    jz      .Lmain_done
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jmp     .Lmain_loop

.Lmain_done:
    # Handle remainder (0 to 3 elements)
    andq    $3, %rcx                # rcx = n % 4

.Lrem_loop:
    jz      .Lrem_done
    vmulsd  (%rsi), %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lrem_loop

.Lrem_done:
    vzeroupper
    ret
