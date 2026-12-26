    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd .LC0(%rip), %ymm15
    addq    %rdi, %rdi              /* two half-steps per time step */

.Lhalf_step:
    /* Source rows 0, 1, and 2, and destination row 1. */
    movq    %rdx, %rbx
    leaq    (%rdx,%rsi,8), %r10
    leaq    (%r10,%rsi,8), %r12
    leaq    (%rcx,%rsi,8), %r11

    movq    %rsi, %r8
    subq    $2, %r8                 /* number of interior rows */

.Lrow:
    movq    $1, %r9                 /* j = 1 */

    /* Vector loop ends at j = 1 + ((n - 2) & -4). */
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax

.Lvector_test:
    cmpq    %rax, %r9
    jge     .Lscalar_setup

    vmovupd (%r10,%r9,8), %ymm0     /* centre */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0   /* left */
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0   /* right */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0     /* up */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0     /* down */
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_test

.Lscalar_setup:
    leaq    -1(%rsi), %rax          /* scalar loop bound: n - 1 */

.Lscalar_test:
    cmpq    %rax, %r9
    jge     .Lrow_done

    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar_test

.Lrow_done:
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    decq    %r8
    jne     .Lrow

    xchgq   %rdx, %rcx              /* swap source and destination */
    decq    %rdi
    jne     .Lhalf_step

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
