        .section .rodata
        .p2align 3
.Ljacobi2d_constant:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd .Ljacobi2d_constant(%rip), %ymm15
        addq    %rdi, %rdi              /* two half-steps per time step */

.Lhalf_step:
        /* Point at source rows 0, 1, 2 and destination row 1. */
        movq    %rdx, %rbx
        leaq    (%rdx,%rsi,8), %r10
        leaq    (%r10,%rsi,8), %r12
        leaq    (%rcx,%rsi,8), %r11
        movq    $1, %r8                 /* i = 1 */

.Lrow:
        /* Vector end: 1 + ((n - 2) & -4). */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax

        movq    $1, %r9                 /* j = 1 */
        cmpq    %rax, %r9
        jge     .Lscalar_test

.Lvector_loop:
        vmovupd (%r10,%r9,8), %ymm0     /* centre */
        vmovupd -8(%r10,%r9,8), %ymm1  /* left */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm1   /* right */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1     /* up */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1     /* down */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        cmpq    %rax, %r9
        jl      .Lvector_loop

.Lscalar_test:
        /* Continue while j < n - 1, equivalently j + 1 < n. */
        leaq    1(%r9), %rax
        cmpq    %rsi, %rax
        jge     .Lrow_finished

        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        incq    %r9
        jmp     .Lscalar_test

.Lrow_finished:
        leaq    (%r10,%rsi,8), %r10
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11

        incq    %r8
        leaq    1(%r8), %rax
        cmpq    %rsi, %rax              /* another row if i + 1 < n */
        jl      .Lrow

        xchgq   %rdx, %rcx              /* swap source and destination */
        decq    %rdi
        jnz     .Lhalf_step

        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
