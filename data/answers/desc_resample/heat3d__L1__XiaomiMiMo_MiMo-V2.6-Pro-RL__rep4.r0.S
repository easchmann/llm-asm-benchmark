/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A, B : n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k.
 *
 * Each "time step" performs
 *      B <- f(A)   on all interior points
 *      A <- f(B)   on all interior points
 * with
 *      f(X)[i][j][k] = X[i][j][k]
 *                      + 0.125 * (X[i+1][j][k] - 2*X[i][j][k] + X[i-1][j][k])
 *                      + 0.125 * (X[i][j+1][k] - 2*X[i][j][k] + X[i][j-1][k])
 *                      + 0.125 * (X[i][j][k+1] - 2*X[i][j][k] + X[i][j][k-1])
 *
 * The innermost direction (k) is contiguous and is processed with AVX
 * 256-bit vectors (4 doubles), with a short scalar tail for the remainder.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */

        leaq    (%rdi,%rdi,1), %r15         /* r15 = 2*tsteps  (total sweeps) */

        movq    %rsi, %rax                  /* rax = n */
        movq    %rax, %rbx
        shlq    $3, %rbx                    /* rbx = 8*n    : row   stride (bytes) */
        movq    %rbx, %rbp
        imulq   %rax, %rbp                  /* rbp = 8*n*n  : plane stride (bytes) */

        leaq    -2(%rax), %rdi              /* rdi = n-2 : interior extent */
        movq    %rdi, %r12
        shrq    $2, %r12                    /* r12 = (n-2) >> 2 : vector trips */

        leaq    8(%rdx,%rbp,1), %r13
        addq    %rbx, %r13                  /* r13 = A + ps + rs + 8  -> element (1,1,1) */
        leaq    8(%rcx,%rbp,1), %r14
        addq    %rbx, %r14                  /* r14 = B + ps + rs + 8  -> element (1,1,1) */

        movq    %rbx, %rdx
        negq    %rdx                        /* rdx = -row   stride */
        movq    %rbp, %r10
        negq    %r10                        /* r10 = -plane stride */

        vbroadcastsd .LC0(%rip), %ymm13     /* 0.125 in all 4 lanes */

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
.Lsweep:
        movq    %r13, %r8                   /* src pointer (step in k) */
        movq    %r14, %r9                   /* dst pointer (step in k) */
        movq    %rdi, %r11                  /* i counter = n-2 planes */

.Lplane:
        movq    %rdi, %rcx                  /* j counter = n-2 rows  */

.Lrow:
        movq    %r12, %rax
        testq   %rax, %rax
        je      .Ltail_begin

        .p2align 4
.Lvec:
        vmovupd (%r8), %ymm0                /* src[i][j][k]   */
        vmovupd 8(%r8), %ymm1               /* src[i][j][k+1] */
        vmovupd -8(%r8), %ymm2              /* src[i][j][k-1] */
        vmovupd (%r8,%rbx,1), %ymm3         /* src[i][j+1][k] */
        vmovupd (%r8,%rdx,1), %ymm4         /* src[i][j-1][k] */
        vmovupd (%r8,%rbp,1), %ymm5         /* src[i+1][j][k] */
        vmovupd (%r8,%r10,1), %ymm6         /* src[i-1][j][k] */

        vaddpd  %ymm0, %ymm0, %ymm7         /* 2*c */
        vsubpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1         /* k  direction second difference */
        vmulpd  %ymm13, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* j  direction second difference */
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5         /* i  direction second difference */
        vmulpd  %ymm13, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd %ymm0, (%r9)                /* dst[i][j][k] */

        addq    $32, %r8
        addq    $32, %r9
        decq    %rax
        jnz     .Lvec

.Ltail_begin:
        movq    %rdi, %rax
        andq    $3, %rax                    /* (n-2) & 3 leftover points */
        jz      .Lrow_done

        .p2align 4
.Ltail:
        vmovsd  (%r8), %xmm0
        vmovsd  8(%r8), %xmm1
        vmovsd  -8(%r8), %xmm2
        vmovsd  (%r8,%rbx,1), %xmm3
        vmovsd  (%r8,%rdx,1), %xmm4
        vmovsd  (%r8,%rbp,1), %xmm5
        vmovsd  (%r8,%r10,1), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm13, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        vmovsd  %xmm0, (%r9)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rax
        jnz     .Ltail

.Lrow_done:
        /* r8/r9 now point at (i,j,n-1); advance to (i,j+1,1) : +2 doubles */
        addq    $16, %r8
        addq    $16, %r9
        decq    %rcx
        jnz     .Lrow

        /* end of plane: advance to (i+1,1,1) : +2 more row strides */
        addq    %rbx, %r8
        addq    %rbx, %r8
        addq    %rbx, %r9
        addq    %rbx, %r9
        decq    %r11
        jnz     .Lplane

        /* swap source and destination for the next sweep */
        xchg    %r13, %r14
        decq    %r15
        jnz     .Lsweep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size heat3d, .-heat3d

        .section .rodata,"a",@progbits
        .align 32
.LC0:
        .quad 0x3fc0000000000000             /* 0.125 */

        .section .note.GNU-stack,"",@progbits
