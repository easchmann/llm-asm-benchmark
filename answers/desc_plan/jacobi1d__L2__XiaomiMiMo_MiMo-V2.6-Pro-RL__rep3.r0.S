/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B   (all callee-copied)
 *
 * Per timestep:
 *   pass 1: for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   pass 2: for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 * Elements 0 and n-1 of both arrays are never written.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.  Uses AVX (256-bit) only.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        /* ---------------- prologue ---------------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 5 pushes keep %rsp 16-byte aligned (entry: rsp = 16k+8). */

        movq    %rdi, %rbx              /* rbx = tsteps            */
        movq    %rsi, %r12              /* r12 = n                 */
        movq    %rdx, %r13              /* r13 = A base            */
        movq    %rcx, %r14              /* r14 = B base            */

        /* defensive guards (contract says tsteps >= 1, n >= 3) */
        testq   %rbx, %rbx
        jle     .Ldone
        leaq    -2(%r12), %r15          /* r15 = cnt = n-2  (interior elems) */
        testq   %r15, %r15
        jle     .Ldone

        vmovupd .LC0(%rip), %ymm6       /* [3.0 3.0 3.0 3.0] */
        vmovsd  .LC1(%rip), %xmm7       /* 3.0               */

        .p2align 4
.Lstep:
        /* =========================================================
         * PASS 1 :  A -> B
         *   rax = &src[j-1]  (load base),  rcx = &dst[j]  (store base)
         *   j = 1 + 4q,  q = 0 .. nchunks-1
         * ========================================================= */
        movq    %r13, %rax              /* &A[0]      == &A[j-1], j = 1 */
        leaq    8(%r14), %rcx           /* &B[1]      == &B[j]          */
        movq    %r15, %r8
        shrq    $2, %r8                 /* nchunks = (n-2) >> 2         */
        je      .Lp1_tail

        .p2align 4
.Lp1_vec:
        vmovupd (%rax),   %ymm0         /* A[j-1 .. j+2] */
        vmovupd 8(%rax),  %ymm1         /* A[j   .. j+3] */
        vmovupd 16(%rax), %ymm2         /* A[j+1 .. j+4] */
        vaddpd  %ymm1, %ymm0, %ymm0     /* (A[i-1] + A[i])        */
        vaddpd  %ymm2, %ymm0, %ymm0     /* + A[i+1]               */
        vdivpd  %ymm6, %ymm0, %ymm0     /* / 3.0                  */
        vmovupd %ymm0, (%rcx)           /* B[j .. j+3]            */
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r8
        jnz     .Lp1_vec

.Lp1_tail:
        movq    %r15, %r11
        andq    $3, %r11                /* leftover = (n-2) & 3   */
        leaq    8(%rax), %rdi           /* &A[i0], i0 = 1 + 4*nchunks */
        movq    %rcx, %rsi              /* &B[i0]                        */
        testq   %r11, %r11
        je      .Lp2_start

        .p2align 4
.Lp1_tail_loop:
        vmovsd  -8(%rdi), %xmm0         /* A[i-1] */
        vmovsd  (%rdi),   %xmm1         /* A[i]   */
        vmovsd  8(%rdi),  %xmm2         /* A[i+1] */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)           /* B[i]   */
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r11
        jnz     .Lp1_tail_loop

        /* =========================================================
         * PASS 2 :  B -> A   (same code, A and B exchanged)
         * ========================================================= */
.Lp2_start:
        movq    %r14, %rax              /* &B[0] = &B[j-1] (j=1) */
        leaq    8(%r13), %rcx           /* &A[1] = &A[j]         */
        movq    %r15, %r8
        shrq    $2, %r8
        je      .Lp2_tail

        .p2align 4
.Lp2_vec:
        vmovupd (%rax),   %ymm0         /* B[j-1 .. j+2] */
        vmovupd 8(%rax),  %ymm1         /* B[j   .. j+3] */
        vmovupd 16(%rax), %ymm2         /* B[j+1 .. j+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)           /* A[j .. j+3]   */
        addq    $32, %rax
        addq    $32, %rcx
        decq    %r8
        jnz     .Lp2_vec

.Lp2_tail:
        movq    %r15, %r11
        andq    $3, %r11
        leaq    8(%rax), %rdi           /* &B[i0] */
        movq    %rcx, %rsi              /* &A[i0] */
        testq   %r11, %r11
        je      .Lstep_next

        .p2align 4
.Lp2_tail_loop:
        vmovsd  -8(%rdi), %xmm0         /* B[i-1] */
        vmovsd  (%rdi),   %xmm1         /* B[i]   */
        vmovsd  8(%rdi),  %xmm2         /* B[i+1] */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)           /* A[i]   */
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r11
        jnz     .Lp2_tail_loop

.Lstep_next:
        decq    %rbx                    /* next timestep */
        jnz     .Lstep

        /* ---------------- epilogue ---------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .balign 32
.LC0:
        .double 3.0, 3.0, 3.0, 3.0
        .balign 8
.LC1:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
