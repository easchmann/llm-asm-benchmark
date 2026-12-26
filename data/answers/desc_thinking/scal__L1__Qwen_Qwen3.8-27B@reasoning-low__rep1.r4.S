    .globl scal

scal:
    # rdi = n, xmm0 = a, rsi = x
    subq        $16, %rsp
    movsd       %xmm0, (%rsp)          # save a to stack

    movq        %rdi, %r8
    vbroadcastsd (%rsp), %ymm0         # ymm0 = [a, a, a, a]

    movq        %r8, %r9
    shrq        $2, %r9                # r9 = n / 4
    andq        $3, %r8                # r8 = n % 4

    # Main loop: process 4 doubles per iteration
    testq       %r9, %r9
    jz          .Ltail

.Lloop:
    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     %ymm1, (%rsi)
    addq        $32, %rsi
    decq        %r9
    jnz         .Lloop

    # Tail: process remaining 1-3 doubles
.Ltail:
    jz          .Ldone

.Ltail_loop:
    movsd       (%rsi), %xmm1
    mulsd       (%rsp), %xmm1
    movsd       %xmm1, (%rsi)
    addq        $8, %rsi
    decq        %r8
    jnz         .Ltail_loop

.Ldone:
    vzeroupper
    addq        $16, %rsp
    ret
