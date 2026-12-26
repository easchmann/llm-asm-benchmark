        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        vbroadcastsd .LC0(%rip), %ymm15
        addq    %rdi, %rdi              /* two half-steps per time step */

.Lhalf_step:
        movq    %rsi, %rax
        shlq    $3, %rax                /* row stride in bytes */

        movq    %rdx, %rbx              /* source row i-1: initially row 0 */
        leaq    (%rdx,%rax), %r10       /* source row i: initially row 1 */
        leaq    (%r10,%rax), %r12       /* source row i+1: initially row 2 */
        leaq    (%rcx,%rax), %r11       /* destination row i */

        leaq    -2(%rsi), %r8           /* number of interior rows */

.Lrow_loop:
        /* Vector loop bound: 1 + ((n - 2) & -4). */
        movq    %rsi, %rax
        subq    $2, %rax
        andq    $-4, %rax
        addq    $1, %rax

        movq    $1, %r9                 /* j = 1 */

.Lvector_loop:
        cmpq    %rax, %r9
        jge     .Lscalar_part

        vmovupd (%r10,%r9,8), %ymm0     /* centre */
        vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0  /* left */
        vaddpd   8(%r10,%r9,8), %ymm0, %ymm0  /* right */
        vaddpd  (%r12,%r9,8), %ymm0, %ymm0    /* row i+1 */
        vaddpd  (%rbx,%r9,8), %ymm0, %ymm0    /* row i-1 */
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        jmp     .Lvector_loop

.Lscalar_part:
        leaq    -1(%rsi), %rax          /* scalar loop stops at j = n-1 */

.Lscalar_loop:
        cmpq    %rax, %r9
        jge     .Lnext_row

        vmovsd  (%r10,%r9,8), %xmm0     /* centre */
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0  /* left */
        vaddsd   8(%r10,%r9,8), %xmm0, %xmm0  /* right */
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0    /* row i+1 */
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0    /* row i-1 */
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)

        incq    %r9
        jmp     .Lscalar_loop

.Lnext_row:
        movq    %rsi, %rax
        shlq    $3, %rax
        addq    %rax, %rbx
        addq    %rax, %r10
        addq    %rax, %r12
        addq    %rax, %r11

        decq    %r8
        jnz     .Lrow_loop

        xchgq   %rdx, %rcx              /* swap source and destination */
        decq    %rdi
        jnz     .Lhalf_step

        popq    %r12
        popq    %rbx
        vzeroupper
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
