    .text
    .globl scal
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # Broadcast a across all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Number of full 4-element blocks
    movq    %rdi, %r8
    andq    $-4, %r8

    # Pointer to the tail (first element not covered by the vector loop)
    leaq    (%rsi, %r8, 8), %rdx

    # If there are no full blocks, go to the tail directly
    testq   %r8, %r8
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    cmpq    %rdx, %rsi
    jb      .Lvec_loop

.Ltail:
    # Remaining elements: n mod 4
    andq    $3, %rdi
    jz      .Ldone

.Ltail_loop:
    vmulsd  (%rdx), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret

    .section .note.GNU-stack,"",@progbits
