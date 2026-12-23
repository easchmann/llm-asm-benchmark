        .section .rodata
        .p2align 3
.LC_0_2:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd .LC_0_2(%rip), %ymm15
        addq    %rdi, %rdi              /* two half-steps per time step */

        /* Vector columns end at 1 + ((n - 2) & -4). */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax

        /*
         * Keep n-1 in rsi.  An address of the form
         * 8(base,rsi,8) then advances by exactly 8*n bytes.
         */
        decq    %rsi

.Lhalf_step:
        movq    %rdx, %rbx                    /* source row 0 */
        leaq    8(%rdx,%rsi,8), %r10          /* source row 1 */
        leaq    8(%r10,%rsi,8), %r12          /* source row 2 */
        leaq    8(%rcx,%rsi,8), %r11          /* destination row 1 */
        movq    $1, %r8                       /* i = 1 */

.Lrow:
        movq    $1, %r9                       /* j = 1 */

.Lvector_test:
        cmpq    %rax, %r9
        jge     .Lscalar_test

        vmovupd (%r10,%r9,8), %ymm0           /* centre */
        vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0  /* left */
        vaddpd  8(%r10,%r9,8), %ymm0, %ymm0   /* right */
        vaddpd  (%r12,%r9,8), %ymm0, %ymm0    /* row i+1 */
        vaddpd  (%rbx,%r9,8), %ymm0, %ymm0    /* row i-1 */
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        jmp     .Lvector_test

.Lscalar_test:
        cmpq    %rsi, %r9                   /* stop when j >= n-1 */
        jge     .Lnext_row

        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        incq    %r9
        jmp     .Lscalar_test

.Lnext_row:
        leaq    8(%r10,%rsi,8), %r10
        leaq    8(%rbx,%rsi,8), %rbx
        leaq    8(%r12,%rsi,8), %r12
        leaq    8(%r11,%rsi,8), %r11

        incq    %r8
        cmpq    %rsi, %r8                   /* continue while i < n-1 */
        jl      .Lrow

        xchgq   %rdx, %rcx                  /* swap source and destination */
        decq    %rdi
        jnz     .Lhalf_step

        popq    %r12
        popq    %rbx
        vzeroupper
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
