/* jacobi1d: 1-D Jacobi iteration (3-point stencil), x86-64 SysV ABI
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1 .. n-2
 *
 * Uses AVX (4 doubles per vector) with scalar remainder for each sweep.
 * Only caller-saved registers are used, so no stack frame is needed.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        vbroadcastsd .LCthree(%rip), %ymm5   /* all lanes = 3.0           */
        leaq -5(%rsi), %r9                   /* largest vector start i (n-5) */
        leaq -2(%rsi), %r10                  /* last interior index (n-2)    */

.Ltimestep:
        /* ---- Sweep 1: B <- stencil(A) ---- */
        movl $1, %eax                        /* i = 1                     */
.Lb_vec:
        cmpq %r9, %rax                       /* while (i <= n-5)          */
        jg   .Lb_scalar
        vmovupd -8(%rdx,%rax,8), %ymm0       /* A[i-1 .. i+2]             */
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0  /* + A[i .. i+3]             */
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0 /* + A[i+1 .. i+4]           */
        vdivpd  %ymm5, %ymm0, %ymm0          /* / 3                       */
        vmovupd %ymm0, (%rcx,%rax,8)         /* B[i .. i+3]               */
        addq $4, %rax
        jmp  .Lb_vec
.Lb_scalar:
        cmpq %r10, %rax                      /* while (i <= n-2)          */
        jg   .Lb_done
        vmovsd -8(%rdx,%rax,8), %xmm0
        vaddsd (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd %xmm5, %xmm0, %xmm0
        vmovsd %xmm0, (%rcx,%rax,8)          /* B[i]                      */
        incq %rax
        jmp  .Lb_scalar
.Lb_done:

        /* ---- Sweep 2: A <- stencil(B) ---- */
        movl $1, %eax                        /* i = 1                     */
.La_vec:
        cmpq %r9, %rax                       /* while (i <= n-5)          */
        jg   .La_scalar
        vmovupd -8(%rcx,%rax,8), %ymm0       /* B[i-1 .. i+2]             */
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0  /* + B[i .. i+3]             */
        vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0 /* + B[i+1 .. i+4]           */
        vdivpd  %ymm5, %ymm0, %ymm0          /* / 3                       */
        vmovupd %ymm0, (%rdx,%rax,8)         /* A[i .. i+3]               */
        addq $4, %rax
        jmp  .La_vec
.La_scalar:
        cmpq %r10, %rax                      /* while (i <= n-2)          */
        jg   .La_done
        vmovsd -8(%rcx,%rax,8), %xmm0
        vaddsd (%rcx,%rax,8), %xmm0, %xmm0
        vaddsd 8(%rcx,%rax,8), %xmm0, %xmm0
        vdivsd %xmm5, %xmm0, %xmm0
        vmovsd %xmm0, (%rdx,%rax,8)          /* A[i]                      */
        incq %rax
        jmp  .La_scalar
.La_done:

        decq %rdi                            /* --tsteps (>= 1 given)     */
        jnz  .Ltimestep

        vzeroupper
        ret
        .size jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.LCthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
