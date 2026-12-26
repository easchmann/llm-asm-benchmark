    .section .text
    .globl scal
    .type scal, @function
scal:
    # %edi = n, %xmm0 = a, %rsi = x

    # Move 'a' to %xmm1 to preserve %xmm0 for other uses if needed
    movsd %xmm0, %xmm1

    # Compute end pointer
    leaq (%rsi,%rdi,8), %r8

    # Counter
    movq %rdi, %rdx

    # Broadcast a to 256-bit for main loop
    vbroadcastsd %xmm1, %ymm0

    # Main loop: 4 doubles per iteration
.Lmain:
    cmpq $4, %rdx
    jl .Ltail

    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    subq $4, %rdx
    jmp .Lmain

.Ltail:
    # Process remaining 0-3 elements
    testq %rdx, %rdx
    jz .Ldone

.Ltail_loop:
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    decq %rdx
    jnz .Ltail_loop

.Ldone:
    ret
    .size scal, .-scal
