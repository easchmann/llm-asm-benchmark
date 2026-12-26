        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Preserve the arguments and precompute loop bounds. */
        movq    %rdx, %r13              /* A */
        movq    %rcx, %r14              /* B */
        movq    %rdi, %r15              /* remaining time steps */
        leaq    0(,%rsi,8), %rbp         /* row stride = 8*n */
        leaq    -2(%rsi), %rbx           /* m = n-2 */

        movq    %rbx, %rdi
        shlq    $3, %rdi                /* row_bytes = 8*m */

        movq    %rbx, %r12
        shrq    $2, %r12
        shlq    $5, %r12                /* vec_bytes = 32*floor(m/4) */

        vbroadcastsd .LC0(%rip), %ymm5

.Ltime_loop:
        /* First sweep: source A, destination B, starting at row 1. */
        leaq    8(%r13,%rbp), %r8        /* A row i,   column 1 */
        leaq    8(%r13), %r9             /* A row i-1, column 1 */
        leaq    8(%r13,%rbp,2), %r10     /* A row i+1, column 1 */
        leaq    8(%r14,%rbp), %r11       /* B row i,   column 1 */
        movq    %rbx, %rcx

.Lrow_ab:
        xorl    %eax, %eax               /* k = 0 */
        cmpq    %r12, %rax
        jae     .Lscalar_test_ab

.Lvector_ab:
        vmovupd (%r8,%rax), %ymm0         /* center */
        vmovupd -8(%r8,%rax), %ymm1       /* left */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r8,%rax), %ymm2        /* right */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r10,%rax), %ymm3        /* down */
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r9,%rax), %ymm4         /* up */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rax)

        addq    $32, %rax
        cmpq    %r12, %rax
        jb      .Lvector_ab

.Lscalar_test_ab:
        cmpq    %rdi, %rax
        jae     .Lrow_ab_done

.Lscalar_ab:
        vmovsd  (%r8,%rax), %xmm0
        vmovsd  -8(%r8,%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r8,%rax), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r10,%rax), %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%r9,%rax), %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax)

        addq    $8, %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_ab

.Lrow_ab_done:
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
        decq    %rcx
        jnz     .Lrow_ab

        /* Second sweep: source B, destination A. */
        leaq    8(%r14,%rbp), %r8        /* B row i,   column 1 */
        leaq    8(%r14), %r9             /* B row i-1, column 1 */
        leaq    8(%r14,%rbp,2), %r10     /* B row i+1, column 1 */
        leaq    8(%r13,%rbp), %r11       /* A row i,   column 1 */
        movq    %rbx, %rcx

.Lrow_ba:
        xorl    %eax, %eax
        cmpq    %r12, %rax
        jae     .Lscalar_test_ba

.Lvector_ba:
        vmovupd (%r8,%rax), %ymm0
        vmovupd -8(%r8,%rax), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r8,%rax), %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r10,%rax), %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r9,%rax), %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rax)

        addq    $32, %rax
        cmpq    %r12, %rax
        jb      .Lvector_ba

.Lscalar_test_ba:
        cmpq    %rdi, %rax
        jae     .Lrow_ba_done

.Lscalar_ba:
        vmovsd  (%r8,%rax), %xmm0
        vmovsd  -8(%r8,%rax), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r8,%rax), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r10,%rax), %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%r9,%rax), %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax)

        addq    $8, %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_ba

.Lrow_ba_done:
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
        decq    %rcx
        jnz     .Lrow_ba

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

        .section .note.GNU-stack,"",@progbits
