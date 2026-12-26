.globl dot
.type dot, @function

dot:
    push %r15
    push %r14
    push %r13
    push %r12

    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = x
    mov %rdx, %r14          # r14 = y

    mov %r12, %r15
    shr $2, %r15            # r15 = n / 4 (main loop count)
    and $3, %r12            # r12 = n % 4 (tail count)

    vpxor %ymm0, %ymm0, %ymm0

.Lmain:
    test %r15, %r15
    jz .Lmain_done
    dec %r15
    vmovupd (%r14), %ymm1
    vmulpd (%r13), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %r13
    addq $32, %r14
    jmp .Lmain

.Lmain_done:
    # Reduce ymm0 = [a,b,c,d] to xmm0 = [a+c, b+d]
    vextractf128 $0, %ymm0, %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Tail: process remaining scalar elements
    test %r12, %r12
    jz .Lfinalize

.Ltail:
    movsd (%r14), %xmm1
    mulsd (%r13), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r13
    addq $8, %r14
    decq %r12
    jnz .Ltail

.Lfinalize:
    # Horizontal sum: xmm0[0] + xmm0[1]
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

    pop %r12
    pop %r13
    pop %r14
    pop %r15
    ret

.size dot, .-dot
