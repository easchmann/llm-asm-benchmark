        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* tsteps */
        movq    %rsi, %r14              /* n */
        movq    %rdx, %r12              /* A */
        movq    %rcx, %r13              /* B */
        leaq    -2(%rsi), %rbp          /* number of interior rows/columns */

        movq    %rsi, %rbx
        shlq    $3, %rbx                /* row size in bytes */
        movq    %rbx, %rsi
        negq    %rsi                    /* negative row stride */

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.2 in every lane */

.Ltime_loop:
        /* Compute the interior of B from A. */
        movq    %rbp, %r9
        leaq    (%r12,%rbx), %r10       /* A row 1 */
        leaq    (%r13,%rbx), %r11       /* B row 1 */

.Lb_row_loop:
        leaq    8(%r10), %rax           /* input, column 1 */
        leaq    8(%r11), %rdx           /* output, column 1 */
        leaq    (%r10,%r14,8), %rcx
        leaq    -32(%rcx), %rdi         /* end of vector-start positions */
        subq    $8, %rcx                /* one past the last interior column */

.Lb_vector_test:
        cmpq    %rdi, %rax
        jae     .Lb_scalar_test

        vmovupd (%rax), %ymm0           /* center */
        vmovupd -8(%rax), %ymm1         /* left */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax), %ymm1          /* right */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax,%rbx), %ymm1      /* row below */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax,%rsi), %ymm1      /* row above */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        jmp     .Lb_vector_test

.Lb_scalar_test:
        cmpq    %rcx, %rax
        jae     .Lb_row_done

        vmovsd  (%rax), %xmm0
        vmovsd  -8(%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rbx), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rsi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)

        addq    $8, %rax
        addq    $8, %rdx
        jmp     .Lb_scalar_test

.Lb_row_done:
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %r9
        jnz     .Lb_row_loop

        /* Compute the interior of A from the newly computed B. */
        movq    %rbp, %r9
        leaq    (%r13,%rbx), %r10       /* B row 1 */
        leaq    (%r12,%rbx), %r11       /* A row 1 */

.La_row_loop:
        leaq    8(%r10), %rax
        leaq    8(%r11), %rdx
        leaq    (%r10,%r14,8), %rcx
        leaq    -32(%rcx), %rdi
        subq    $8, %rcx

.La_vector_test:
        cmpq    %rdi, %rax
        jae     .La_scalar_test

        vmovupd (%rax), %ymm0
        vmovupd -8(%rax), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax,%rbx), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax,%rsi), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)

        addq    $32, %rax
        addq    $32, %rdx
        jmp     .La_vector_test

.La_scalar_test:
        cmpq    %rcx, %rax
        jae     .La_row_done

        vmovsd  (%rax), %xmm0
        vmovsd  -8(%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rbx), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rax,%rsi), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)

        addq    $8, %rax
        addq    $8, %rdx
        jmp     .La_scalar_test

.La_row_done:
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %r9
        jnz     .La_row_loop

        decq    %r15
        jnz     .Ltime_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
