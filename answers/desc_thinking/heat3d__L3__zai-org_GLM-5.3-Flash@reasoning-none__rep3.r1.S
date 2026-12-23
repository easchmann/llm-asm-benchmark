/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3-D heat / diffusion stencil (Jacobi style), GNU assembler, AT&T syntax,
 * x86-64 System V ABI, Linux.
 *
 * Per timestep one pass writes, for every interior cell (1<=i,j,k<=n-2):
 *
 *   B[i][j][k] = A[i][j][k]
 *              + 0.125*(A[i-1][j][k] - 2*A[i][j][k] + A[i+1][j][k])
 *              + 0.125*(A[i][j-1][k] - 2*A[i][j][k] + A[i][j+1][k])
 *              + 0.125*(A[i][j][k-1] - 2*A[i][j][k] + A[i][j][k+1])
 *
 * followed by the identical pass from B back into A.  Boundary cells of
 * both arrays are only read, never written.
 *
 * Algebraically the body equals
 *       result = 0.125 * (2*center + sum of the six neighbours)
 * which is what the code evaluates.
 *
 * Element (i,j,k) is at ((i*n + j)*n + k) doubles.  The k axis (stride 1)
 * is vectorised four lanes at a time with 256-bit AVX (no AVX-512, no
 * legacy-SSE encodings).  All row pointers for the i-1/i+1/j-1/j+1/
 * centre/destination rows are advanced incrementally so the inner loops
 * contain no multiplications.  Remainder lanes of each k-row are done
 * scalar.  Everything is derived from the runtime n.
 *
 * Note: the 0.125 constant occupies a full 32 bytes (four identical
 * quads).  VMOVDDUP with a 256-bit memory operand duplicates quadword 0
 * into lanes 0-1 and quadword 2 into lanes 2-3, so all four quads must
 * be defined; reading past an 8-byte constant is what broke larger n
 * before (lanes 2-3 picked up garbage and NaNs flooded the stencils).
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        .byte   0xf3,0x0f,0x1e,0xfa     /* endbr64 (no-op if CET unused)  */

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp               /* (%rsp)=sweeps left, 8(%rsp)=i counter */

        movq    %rdi, %rbx              /* rbx = timesteps still to run   */
        movq    %rsi, %r12              /* r12 = n                        */
        movq    %rdx, %r13              /* r13 = A                        */
        movq    %rcx, %r14              /* r14 = B                        */
        movq    %rsi, %rbp
        shlq    $3, %rbp                /* rbp = 8n = row stride in bytes */
        leaq    -2(%r12), %r11
        shrq    $2, %r11                /* r11 = (n-2)/4 = YMM chunks/row */
        vmovddup .LC125(%rip), %ymm15   /* all lanes of ymm15 = 0.125     */

        testq   %rbx, %rbx
        je      .Ldone

.Ltime:                                 /* ---------------- one timestep -------- */
        movq    $2, (%rsp)              /* two sweeps: A->B, then B->A    */
.Lpass:
        /* ---- sweep start: source = r13, destination = r14 ---- */

        leaq    -2(%r12), %rsi          /* m = n-2 interior rows/cols     */
        movq    %rsi, 8(%rsp)           /* i counter = m                  */
        movq    %rsi, %r15              /* j counter  = m                 */

        movq    %rbp, %rcx
        imulq   %r12, %rcx              /* rcx = 8*n*n: plane stride      */
        leaq    (%r13,%rcx), %r9        /* r9  = row (1,0)  : j-1 source  */
        leaq    (%r9,%rbp), %rdx        /* rdx = row (1,1)  : centre      */
        leaq    (%rdx,%rbp), %r10       /* r10 = row (1,2)  : j+1 source  */
        leaq    (%rdx,%rcx), %r8        /* r8  = row (2,1)  : i+1 source  */
        leaq    (%r13,%rbp), %rdi       /* rdi = row (0,1)  : i-1 source  */
        movq    %r14, %rax
        subq    %r13, %rax              /* rax = dst - src                */
        leaq    (%rdx,%rax), %rcx       /* rcx = destination row (1,1)    */

.Ljloop:
        movl    $8, %eax                /* rax = byte offset of k = 1     */
        movq    %r11, %rsi
        testq   %rsi, %rsi
        je      .Ltail

        .p2align 4
.Lvecloop:
        /* computes destination elements k0 .. k0+3, where k0 = rax/8 */
        vmovupd (%rdx,%rax), %ymm0      /* centre        c[k0  ..k0+3]    */
        vmovupd -8(%rdx,%rax), %ymm1    /* k-1 neighbour c[k0-1..k0+2]    */
        vmovupd 8(%rdx,%rax), %ymm2     /* k+1 neighbour c[k0+1..k0+4]    */
        vmovupd (%rdi,%rax), %ymm3      /* row i-1                        */
        vmovupd (%r8,%rax), %ymm4       /* row i+1                        */
        vmovupd (%r9,%rax), %ymm5       /* row j-1                        */
        vmovupd (%r10,%rax), %ymm6      /* row j+1                        */
        vaddpd  %ymm4, %ymm3, %ymm3     /* (i-1) + (i+1)                  */
        vaddpd  %ymm6, %ymm5, %ymm5     /* (j-1) + (j+1)                  */
        vaddpd  %ymm2, %ymm1, %ymm1     /* (k-1) + (k+1)                  */
        vaddpd  %ymm5, %ymm3, %ymm3     /* i-pair + j-pair                */
        vaddpd  %ymm3, %ymm1, %ymm1     /* + k-pair = six-neighbour sum   */
        vaddpd  %ymm0, %ymm0, %ymm0     /* 2 * centre                     */
        vaddpd  %ymm0, %ymm1, %ymm1     /* 2*centre + neighbour sum       */
        vmulpd  %ymm15, %ymm1, %ymm0    /* * 0.125                        */
        vmovupd %ymm0, (%rcx,%rax)      /* store                          */
        addq    $32, %rax
        decq    %rsi
        jne     .Lvecloop

.Ltail:                                 /* up to 3 leftover k values      */
        leaq    -16(%rbp), %rsi         /* bound = 8*(n-1-1)              */
.Ltailloop:
        cmpq    %rsi, %rax
        ja      .Ljnext
        vmovsd  (%rdx,%rax), %xmm0
        vmovsd  -8(%rdx,%rax), %xmm1
        vmovsd  8(%rdx,%rax), %xmm2
        vmovsd  (%rdi,%rax), %xmm3
        vmovsd  (%r8,%rax), %xmm4
        vmovsd  (%r9,%rax), %xmm5
        vmovsd  (%r10,%rax), %xmm6
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm0
        vmovsd  %xmm0, (%rcx,%rax)
        addq    $8, %rax
        jmp     .Ltailloop

.Ljnext:
        /* all six row pointers advance by one row                    */
        addq    %rbp, %rdi
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %rdx
        addq    %rbp, %rcx
        decq    %r15                    /* j counter                      */
        jne     .Ljloop

        /* row i done: pointers point at "row (i, n-1)" (linear index
           i*n + n-1); advancing them by 2*stride lands exactly on the
           row-(i+1)-start position (i+1)*n + 1 for the next i.       */
        leaq    (%rbp,%rbp), %rax       /* 2 * row stride                 */
        addq    %rax, %rdi
        addq    %rax, %r8
        addq    %rax, %r9
        addq    %rax, %r10
        addq    %rax, %rdx
        addq    %rax, %rcx
        leaq    -2(%r12), %r15          /* j counter = m                  */
        decq    8(%rsp)                 /* i counter                      */
        jne     .Ljloop

        /* sweep complete: exchange A and B roles for the reverse pass */
        movq    %r13, %rax
        movq    %r14, %r13
        movq    %rax, %r14
        decq    (%rsp)                  /* sweep counter                  */
        jne     .Lpass

        decq    %rbx
        jne     .Ltime

.Ldone:
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size heat3d, .-heat3d

        .section .rodata
        .p2align 5                      /* 32-byte aligned                */
.LC125:
        .quad   0x3fc0000000000000      /* 0.125, repeated so that the    */
        .quad   0x3fc0000000000000      /* 32-byte vmovddup read touches  */
        .quad   0x3fc0000000000000      /* only defined data (its lanes   */
        .quad   0x3fc0000000000000      /* 2-3 come from bytes 16..31)    */

        .section .note.GNU-stack,"",@progbits
