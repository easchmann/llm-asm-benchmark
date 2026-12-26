/*
 * jacobi2d(tsteps, n, A, B) — 5-point Jacobi stencil, x86-64 SysV, GNU as.
 *
 *   per step:  B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *              A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i,j <= n-2; borders are read-only and never written.
 *
 * The five adds are executed in the exact left-to-right order of the formula
 * (no FMA), followed by a single multiplication by 0.2.
 *
 * Register use:
 *   r15 = tsteps, r12 = n, r13 = A, r14 = B, rbx = 8*n (row stride, bytes)
 *   ymm0 = 0.2 broadcast to 4 doubles (xmm0 low lane = 0.2 for scalar code)
 *   r8  = row i of the sweep's source array      (src[i][0])
 *   r9  = row i-1 of the source array            (src[i-1][0])
 *   r10 = row i+1 of the source array            (src[i+1][0])
 *   r11 = row i of the sweep's destination array (dst[i][0])
 *   rax = byte offset 8*j of the current column inside the row
 *   rcx = remaining 4-wide vector iterations in the row
 *   rdx = remaining scalar tail elements in the row
 *   rdi = remaining rows in the current sweep
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15                  /* tsteps            */
        movq    %rsi, %r12                  /* n                 */
        movq    %rdx, %r13                  /* A                 */
        movq    %rcx, %r14                  /* B                 */

        /* defensive: empty interior or nothing to do */
        cmpq    $3, %r12
        jl      .Ldone
        testq   %r15, %r15
        jle     .Ldone

        leaq    (,%r12,8), %rbx             /* rbx = 8*n = stride in bytes */
        vbroadcastsd .Lconst(%rip), %ymm0   /* 0.2 in all four lanes  */

        .p2align 4
.Lstep:
        /* =======================================================
         * sweep 1:  write B[i][j] from the five neighbours of A
         * ======================================================= */
        leaq    (%r13,%rbx), %r8            /* A[i][0],   i = 1   */
        movq    %r13, %r9                   /* A[i-1][0]          */
        leaq    (%r13,%rbx,2), %r10         /* A[i+1][0]          */
        leaq    (%r14,%rbx), %r11           /* B[i][0]            */
        movq    %r12, %rdi
        subq    $2, %rdi                    /* n-2 interior rows  */

        .p2align 4
.Lrow1:
        leaq    -2(%r12), %rcx              /* interior width n-2 */
        movq    %rcx, %rdx
        andq    $3, %rdx                    /* scalar tail 0..3   */
        shrq    $2, %rcx                    /* 4-wide iterations  */
        movl    $8, %eax                    /* j = 1 -> 8 bytes   */
        testq   %rcx, %rcx
        jz      .Ltail1

        .p2align 4
.Lvec1:
        vmovupd (%r8,%rax,1), %ymm1         /* A[i][j..j+3]       */
        vaddpd  -8(%r8,%rax,1), %ymm1, %ymm1 /* + A[i][j-1..j+2]  */
        vaddpd  8(%r8,%rax,1), %ymm1, %ymm1  /* + A[i][j+1..j+4]  */
        vaddpd  (%r10,%rax,1), %ymm1, %ymm1  /* + A[i+1][j..j+3]  */
        vaddpd  (%r9,%rax,1), %ymm1, %ymm1   /* + A[i-1][j..j+3]  */
        vmulpd  %ymm0, %ymm1, %ymm1          /* * 0.2             */
        vmovupd %ymm1, (%r11,%rax,1)         /* -> B[i][j..j+3]   */
        addq    $32, %rax
        decq    %rcx
        jnz     .Lvec1

.Ltail1:
        testq   %rdx, %rdx
        jz      .Lnext1
.Lsc1:
        vmovsd  (%r8,%rax,1), %xmm1
        vaddsd  -8(%r8,%rax,1), %xmm1, %xmm1
        vaddsd  8(%r8,%rax,1), %xmm1, %xmm1
        vaddsd  (%r10,%rax,1), %xmm1, %xmm1
        vaddsd  (%r9,%rax,1), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rax,1)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lsc1

.Lnext1:
        addq    %rbx, %r8
        addq    %rbx, %r9
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %rdi
        jnz     .Lrow1

        /* =======================================================
         * sweep 2:  write A[i][j] from the five neighbours of B
         * ======================================================= */
        leaq    (%r14,%rbx), %r8            /* B[i][0],   i = 1   */
        movq    %r14, %r9                   /* B[i-1][0]          */
        leaq    (%r14,%rbx,2), %r10         /* B[i+1][0]          */
        leaq    (%r13,%rbx), %r11           /* A[i][0]            */
        movq    %r12, %rdi
        subq    $2, %rdi                    /* n-2 interior rows  */

        .p2align 4
.Lrow2:
        leaq    -2(%r12), %rcx
        movq    %rcx, %rdx
        andq    $3, %rdx
        shrq    $2, %rcx
        movl    $8, %eax
        testq   %rcx, %rcx
        jz      .Ltail2

        .p2align 4
.Lvec2:
        vmovupd (%r8,%rax,1), %ymm1         /* B[i][j..j+3]       */
        vaddpd  -8(%r8,%rax,1), %ymm1, %ymm1
        vaddpd  8(%r8,%rax,1), %ymm1, %ymm1
        vaddpd  (%r10,%rax,1), %ymm1, %ymm1
        vaddpd  (%r9,%rax,1), %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r11,%rax,1)        /* -> A[i][j..j+3]    */
        addq    $32, %rax
        decq    %rcx
        jnz     .Lvec2

.Ltail2:
        testq   %rdx, %rdx
        jz      .Lnext2
.Lsc2:
        vmovsd  (%r8,%rax,1), %xmm1
        vaddsd  -8(%r8,%rax,1), %xmm1, %xmm1
        vaddsd  8(%r8,%rax,1), %xmm1, %xmm1
        vaddsd  (%r10,%rax,1), %xmm1, %xmm1
        vaddsd  (%r9,%rax,1), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11,%rax,1)
        addq    $8, %rax
        decq    %rdx
        jnz     .Lsc2

.Lnext2:
        addq    %rbx, %r8
        addq    %rbx, %r9
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %rdi
        jnz     .Lrow2

        /* next time step */
        decq    %r15
        jnz     .Lstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lconst:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
