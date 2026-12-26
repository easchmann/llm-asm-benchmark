/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1])/3
 *   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1])/3
 *
 * Uses AVX (vdivpd on ymm) for 4 doubles per iteration plus a scalar tail.
 * Division (not reciprocal multiply) is used so results match "/ 3" exactly.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        testq   %rdi, %rdi
        jle     .Ldone                 /* tsteps <= 0: nothing to do */
        cmpq    $3, %rsi
        jl      .Ldone                 /* n < 3: no interior points  */

        movq    %rsi, %r8
        subq    $2, %r8                /* r8 = interior count = n-2  */
        testq   %r8, %r8
        jle     .Ldone

        vbroadcastsd .Lthree(%rip), %ymm3   /* ymm3 = {3,3,3,3} */

        movq    %rdi, %r9                   /* r9 = timesteps left */

.Ltime_loop:
        /* ===== pass 1: B[1..n-2] <- stencil(A) ===== */
        movq    %rdx, %rsi                  /* src = A */
        movq    %rcx, %rdi                  /* dst = B */
        movq    %r8,  %r10                  /* remaining */
        xorl    %r11d, %r11d
        incq    %r11                        /* i = 1 */

.Lp1_vec:
        cmpq    $4, %r10
        jl      .Lp1_tail
        leaq    (%rsi,%r11,8), %rax
        vmovupd -8(%rax), %ymm0             /* A[i-1 .. i+2] */
        vmovupd (%rax),   %ymm1             /* A[i   .. i+3] */
        vmovupd 8(%rax),  %ymm2             /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        leaq    (%rdi,%r11,8), %rax
        vmovupd %ymm0, (%rax)
        addq    $4, %r11
        subq    $4, %r10
        jmp     .Lp1_vec

.Lp1_tail:
        testq   %r10, %r10
        jle     .Lp1_end
.Lp1_scalar:
        leaq    (%rsi,%r11,8), %rax
        vmovsd  -8(%rax), %xmm0
        vaddsd  (%rax),   %xmm0, %xmm0
        vaddsd  8(%rax),  %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0         /* xmm3 low lane = 3.0 */
        leaq    (%rdi,%r11,8), %rax
        vmovsd  %xmm0, (%rax)
        incq    %r11
        decq    %r10
        jg      .Lp1_scalar
.Lp1_end:

        /* ===== pass 2: A[1..n-2] <- stencil(B) ===== */
        movq    %rcx, %rsi                  /* src = B */
        movq    %rdx, %rdi                  /* dst = A */
        movq    %r8,  %r10
        xorl    %r11d, %r11d
        incq    %r11

.Lp2_vec:
        cmpq    $4, %r10
        jl      .Lp2_tail
        leaq    (%rsi,%r11,8), %rax
        vmovupd -8(%rax), %ymm0
        vmovupd (%rax),   %ymm1
        vmovupd 8(%rax),  %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        leaq    (%rdi,%r11,8), %rax
        vmovupd %ymm0, (%rax)
        addq    $4, %r11
        subq    $4, %r10
        jmp     .Lp2_vec

.Lp2_tail:
        testq   %r10, %r10
        jle     .Lp2_end
.Lp2_scalar:
        leaq    (%rsi,%r11,8), %rax
        vmovsd  -8(%rax), %xmm0
        vaddsd  (%rax),   %xmm0, %xmm0
        vaddsd  8(%rax),  %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        leaq    (%rdi,%r11,8), %rax
        vmovsd  %xmm0, (%rax)
        incq    %r11
        decq    %r10
        jg      .Lp2_scalar
.Lp2_end:

        decq    %r9
        jg      .Ltime_loop

        vzeroupper
.Ldone:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .quad   0x4008000000000000          /* 3.0 */

        .section .note.GNU-stack,"",@progbits
