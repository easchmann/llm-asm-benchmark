/*
 * jacobi2d - 2D Jacobi iteration (AVX2 optimized)
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * System V ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

    .globl jacobi2d
    .type  jacobi2d, @function

    .section .rodata
    .align 32
.Lconst_0_2:
    .quad  0x3FC999999999999A
    .quad  0x3FC999999999999A
    .quad  0x3FC999999999999A
    .quad  0x3FC999999999999A

    .text
jacobi2d:
    pushq  %rbp
    movq   %rsp, %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    pushq  %r8
    pushq  %r9
    pushq  %r10
    pushq  %r11
    subq   $8, %rsp

    /* Save arguments */
    movq   %rdi, %r12       /* r12 = tsteps */
    movq   %rsi, %r13       /* r13 = n      */
    movq   %rdx, %r14       /* r14 = A      */
    movq   %rcx, %r15       /* r15 = B      */

    /* Precompute */
    movq   %r13, %r8
    shlq   $3, %r8          /* r8 = row_stride = n * 8 */
    movq   %r13, %r9
    subq   $2, %r9          /* r9 = n_minus_2          */

    /* Preload 0.2 constant into ymm5 */
    vmovupd .Lconst_0_2(%rip), %ymm5

    /* ===== Timestep loop ===== */
.tstep_loop:

    /* ---- Sweep 1: read A, write B ---- */
    movq   %r14, %r10
    addq   %r8, %r10        /* r10 = &A[1][0] */
    movq   %r15, %r11
    addq   %r8, %r11        /* r11 = &B[1][0] */
    movq   %r9, %rdi        /* rdi = row loop counter */

.sweep1_rows:
    /* Set up pointers for current row */
    leaq   8(%r10), %rax              /* &A[i][1]   */
    leaq   8(%r10), %rbx
    subq   %r8, %rbx                   /* &A[i-1][1] */
    leaq   8(%r10, %r8, 1), %rcx      /* &A[i+1][1] */
    leaq   8(%r11), %rdx              /* &B[i][1]   */

    /* AVX2 main loop: process 4 doubles per iteration */
    movq   %r9, %rsi
    shrq   $2, %rsi                   /* rsi = (n-2) / 4 */

.sweep1_avx2:
    testq  %rsi, %rsi
    jz     .sweep1_tail
    vmovupd -8(%rax), %ymm0           /* left neighbors  */
    vmovupd (%rax), %ymm1             /* current         */
    vmovupd 8(%rax), %ymm2            /* right neighbors */
    vmovupd (%rbx), %ymm3             /* above           */
    vmovupd (%rcx), %ymm4             /* below           */
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm0
    vmulpd  %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%rdx)
    addq   $32, %rax
    addq   $32, %rbx
    addq   $32, %rcx
    addq   $32, %rdx
    decq   %rsi
    jnz    .sweep1_avx2

    /* Scalar tail: handle (n-2) % 4 remaining elements */
.sweep1_tail:
    movq   %r9, %rsi
    andq   $3, %rsi

.sweep1_tail_loop:
    testq  %rsi, %rsi
    jz     .sweep1_row_done
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    addsd   (%rbx), %xmm0
    addsd   (%rcx), %xmm0
    mulsd   .Lconst_0_2(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    addq   $8, %rax
    addq   $8, %rbx
    addq   $8, %rcx
    addq   $8, %rdx
    decq   %rsi
    jmp    .sweep1_tail_loop

.sweep1_row_done:
    addq   %r8, %r10
    addq   %r8, %r11
    decq   %rdi
    jnz    .sweep1_rows

    /* ---- Sweep 2: read B, write A ---- */
    movq   %r15, %r10
    addq   %r8, %r10        /* r10 = &B[1][0] */
    movq   %r14, %r11
    addq   %r8, %r11        /* r11 = &A[1][0] */
    movq   %r9, %rdi        /* row loop counter */

.sweep2_rows:
    leaq   8(%r10), %rax              /* &B[i][1]   */
    leaq   8(%r10), %rbx
    subq   %r8, %rbx                   /* &B[i-1][1] */
    leaq   8(%r10, %r8, 1), %rcx      /* &B[i+1][1] */
    leaq   8(%r11), %rdx              /* &A[i][1]   */

    movq   %r9, %rsi
    shrq   $2, %rsi

.sweep2_avx2:
    testq  %rsi, %rsi
    jz     .sweep2_tail
    vmovupd -8(%rax), %ymm0
    vmovupd (%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vmovupd (%rbx), %ymm3
    vmovupd (%rcx), %ymm4
    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm0
    vmulpd  %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%rdx)
    addq   $32, %rax
    addq   $32, %rbx
    addq   $32, %rcx
    addq   $32, %rdx
    decq   %rsi
    jnz    .sweep2_avx2

.sweep2_tail:
    movq   %r9, %rsi
    andq   $3, %rsi

.sweep2_tail_loop:
    testq  %rsi, %rsi
    jz     .sweep2_row_done
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    addsd   (%rbx), %xmm0
    addsd   (%rcx), %xmm0
    mulsd   .Lconst_0_2(%rip), %xmm0
    movsd   %xmm0, (%rdx)
    addq   $8, %rax
    addq   $8, %rbx
    addq   $8, %rcx
    addq   $8, %rdx
    decq   %rsi
    jmp    .sweep2_tail_loop

.sweep2_row_done:
    addq   %r8, %r10
    addq   %r8, %r11
    decq   %rdi
    jnz    .sweep2_rows

    /* Next timestep */
    decq   %r12
    jnz    .tstep_loop

    /* Epilogue */
    addq   $8, %rsp
    popq   %r11
    popq   %r10
    popq   %r9
    popq   %r8
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.size jacobi2d, .-jacobi2d
