/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        addq    %rdi, %rdi              /* rdi = 2 * tsteps = number of half-steps */
        jle     .Ldone                  /* guard: tsteps <= 0 (spec says >= 1)     */

        movq    %rsi, %r9
        decq    %r9                     /* r9 = n - 1 (exclusive end of interior)  */
        movq    %rsi, %r8
        subq    $2, %r8                 /* r8 = n - 2                               */
        andq    $-4, %r8                /* r8 = (n - 2) & -4                        */
        incq    %r8                     /* r8 = 1 + ((n - 2) & -4)  (vector end)    */

        vbroadcastsd .LC0(%rip), %ymm2  /* ymm2 = 3.0 3.0 3.0 3.0                   */

.Lhalf:
        movq    $1, %rax                /* i = 1                                    */

.Lvec:  cmpq    %r8, %rax
        jge     .Lscal
        /* src[i-1 .. i+2] */
        vmovupd -8(%rdx,%rax,8), %ymm0
        /* src[i   .. i+3] */
        vmovupd   (%rdx,%rax,8), %ymm1
        /* src[i+1 .. i+4] */
        vmovupd  8(%rdx,%rax,8), %ymm3
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0     /* (a + b + c) / 3.0                        */
        vmovupd %ymm0, (%rcx,%rax,8)    /* dst[i .. i+3]                            */
        addq    $4, %rax
        jmp     .Lvec

.Lscal: cmpq    %r9, %rax
        jge     .Lswap
        vmovsd  -8(%rdx,%rax,8), %xmm0
        vaddsd    (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0     /* low lane of ymm2 is 3.0                  */
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lscal

.Lswap: xchgq   %rdx, %rcx              /* swap source and destination              */
        decq    %rdi
        jnz     .Lhalf

.Ldone: vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.LC0:   .double 3.0

        .section .note.GNU-stack,"",@progbits
