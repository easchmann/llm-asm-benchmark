        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        /* Nothing to do for tsteps == 0 or n < 3. */
        testq   %rdi, %rdi
        jz      .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        /* rdi = number of half steps = 2 * tsteps */
        leaq    (%rdi,%rdi), %rdi

        /* ymm15 = 0.2 in all four lanes */
        vbroadcastsd .LC0(%rip), %ymm15

        /* rax = 1 + ((n-2) & -4): end of the vector part (exclusive) */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax

.Lhalfstep:
        /* Row pointers for i starting at 1:
           r10 = source row i, rbx = source row i-1, r12 = source row i+1,
           r11 = destination row i.  Row stride = 8*n bytes. */
        movq    %rdx, %rbx
        leaq    (%rdx,%rsi,8), %r10
        leaq    (%r10,%rsi,8), %r12
        leaq    (%rcx,%rsi,8), %r11

        leaq    -2(%rsi), %r8               /* interior rows remaining: n-2 */

.Lrow:
        movq    $1, %r9                     /* j = 1 */

.Lvec:
        cmpq    %rax, %r9                   /* while (j < rax) */
        jae     .Lscalar

        vmovupd (%r10,%r9,8), %ymm0          /* centre  (i  , j  ) */
        vmovupd -8(%r10,%r9,8), %ymm1        /* left    (i  , j-1) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm2         /* right   (i  , j+1) */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1          /* up      (i-1, j  ) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm2          /* down    (i+1, j  ) */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)

        addq    $4, %r9
        jmp     .Lvec

.Lscalar:
        /* Tail columns j = rax .. n-2.  The loop counter is p = j+1 so that
           the loop test is simply p < n (equivalent to j < n-1). */
        movq    %rax, %r9
        incq    %r9

.Lsc:
        cmpq    %rsi, %r9
        jae     .Lrownext

        vmovsd  -8(%r10,%r9,8), %xmm0        /* centre  (i  , j  ) */
        vmovsd  -16(%r10,%r9,8), %xmm1       /* left    (i  , j-1) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10,%r9,8), %xmm2          /* right   (i  , j+1) */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  -8(%rbx,%r9,8), %xmm1        /* up      (i-1, j  ) */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  -8(%r12,%r9,8), %xmm2        /* down    (i+1, j  ) */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%r11,%r9,8)

        incq    %r9
        jmp     .Lsc

.Lrownext:
        /* Advance all four row pointers by one row: 8*n bytes. */
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r10,%rsi,8), %r10
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11

        decq    %r8
        jnz     .Lrow

        /* The next half step writes into the other matrix. */
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalfstep

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata, "a"
        .align 8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
