        .section .rodata
        .align 8
.LC_point_two:
        .double 0.2

        .text
        .globl jacobi2d
        .type jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd .LC_point_two(%rip), %ymm15
        addq    %rdi, %rdi              /* two half-steps per time step */

.Lhalf_step:
        /* Row pointers for i = 1. */
        leaq    0(,%rsi,8), %rax        /* row size in bytes */
        movq    %rdx, %rbx              /* source row i-1 */
        leaq    (%rdx,%rax), %r10       /* source row i */
        leaq    (%r10,%rax), %r12       /* source row i+1 */
        leaq    (%rcx,%rax), %r11       /* destination row i */
        movq    $1, %r8                 /* i = 1 */

.Lrow_loop:
        /* Vector loop bound: 1 + ((n - 2) & -4). */
        movq    %rsi, %rax
        subq    $2, %rax
        andq    $-4, %rax
        incq    %rax

        movq    $1, %r9                 /* j = 1 */
        cmpq    %rax, %r9
        jge     .Lscalar_setup

.Lvector_loop:
        vmovupd (%r10,%r9,8), %ymm0
        vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0
        vaddpd   8(%r10,%r9,8), %ymm0, %ymm0
        vaddpd  (%r12,%r9,8), %ymm0, %ymm0
        vaddpd  (%rbx,%r9,8), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        cmpq    %rax, %r9
        jl      .Lvector_loop

.Lscalar_setup:
        leaq    -1(%rsi), %rax          /* scalar bound: n - 1 */
        cmpq    %rax, %r9
        jge     .Lrow_done

.Lscalar_loop:
        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd   8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        incq    %r9
        cmpq    %rax, %r9
        jl      .Lscalar_loop

.Lrow_done:
        leaq    0(,%rsi,8), %rax
        addq    %rax, %rbx
        addq    %rax, %r10
        addq    %rax, %r12
        addq    %rax, %r11

        incq    %r8
        leaq    1(%r8), %rax
        cmpq    %rsi, %rax              /* continue while i < n - 1 */
        jl      .Lrow_loop

        xchgq   %rdx, %rcx              /* swap source and destination */
        decq    %rdi
        jne     .Lhalf_step

        popq    %r12
        popq    %rbx
        vzeroupper
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
