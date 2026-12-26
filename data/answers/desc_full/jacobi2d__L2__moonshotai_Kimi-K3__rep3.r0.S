    .macro STENCIL src, dst
        /* r10 = source row above, r11 = source row,
           r12 = source row below, r13 = destination row. */
        leaq    8(\src), %r10
        leaq    (%r10,%r9), %r11
        leaq    (%r11,%r9), %r12
        leaq    8(\dst,%r9), %r13
        movq    %r8, %r14

1:
        xorl    %eax, %eax

2:      /* Four interior columns per iteration. */
        cmpq    %r15, %rax
        jae     3f
        vmovupd (%r11,%rax,8), %ymm0      /* center */
        vaddpd  -8(%r11,%rax,8), %ymm0, %ymm0   /* left  */
        vaddpd   8(%r11,%rax,8), %ymm0, %ymm0   /* right */
        vaddpd  (%r12,%rax,8), %ymm0, %ymm0     /* below */
        vaddpd  (%r10,%rax,8), %ymm0, %ymm0     /* above */
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        addq    $4, %rax
        jmp     2b

3:      /* Remaining interior columns. */
        cmpq    %r8, %rax
        jae     4f
        vmovsd  (%r11,%rax,8), %xmm0      /* center */
        vaddsd  -8(%r11,%rax,8), %xmm0, %xmm0   /* left  */
        vaddsd   8(%r11,%rax,8), %xmm0, %xmm0   /* right */
        vaddsd  (%r12,%rax,8), %xmm0, %xmm0     /* below */
        vaddsd  (%r10,%rax,8), %xmm0, %xmm0     /* above */
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        incq    %rax
        jmp     3b

4:
        addq    %r9, %r10
        addq    %r9, %r11
        addq    %r9, %r12
        addq    %r9, %r13
        decq    %r14
        jne     1b
    .endm


    .section .rodata
    .p2align 3
.LC0:
    .quad   0x3fc999999999999a      /* 0.2 */


    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rsi, %r8
    subq    $2, %r8                 /* interior rows/columns: n - 2 */
    leaq    (,%rsi,8), %r9          /* row stride in bytes */

    movq    %r8, %r15
    andq    $-4, %r15               /* vector loop bound in columns */

    vbroadcastsd .LC0(%rip), %ymm5  /* 0.2 in every lane */

    testq   %rdi, %rdi
    jle     .Ldone

.Ltime_loop:
    /* First half-step: B <- 0.2 * stencil(A). */
    STENCIL %rdx, %rcx

    /* Second half-step: A <- 0.2 * stencil(B). */
    STENCIL %rcx, %rdx

    decq    %rdi
    jne     .Ltime_loop

.Ldone:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
