    .globl scal
    .type scal, @function

scal:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    subq    $16, %rsp

    # Store 'a' for vector broadcast
    movsd   %xmm0, 8(%rsp)

    # r12 = n, r13 = x
    movq    %rdi, %r12
    movq    %rsi, %r13

    # Split n into groups of 4 and remainder
    movq    %r12, %rbx
    shrq    $2, %rbx          # rbx = n / 4
    andq    $3, %r12          # r12 = n % 4

    # Broadcast a to all 4 lanes of ymm1
    vbroadcastsd 8(%rsp), %ymm1

    # Main AVX loop: process 4 doubles per iteration
    testq   %rbx, %rbx
    jz      .Ltail

.Lloop:
    vmovupd (%r13), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    addq    $32, %r13
    decq    %rbx
    jnz     .Lloop

.Ltail:
    # Handle 0-3 remaining elements (scalar)
    testq   %r12, %r12
    jz      .Ldone

    movsd   8(%rsp), %xmm2

.Ltail_loop:
    testq   %r12, %r12
    jz      .Ldone
    vmovsd  (%r13), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    addq    $8, %r13
    decq    %r12
    jmp     .Ltail_loop

.Ldone:
    addq    $16, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size scal, .-scal
