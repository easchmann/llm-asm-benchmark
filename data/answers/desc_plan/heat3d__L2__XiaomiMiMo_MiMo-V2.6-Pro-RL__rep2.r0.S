/*
 * heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses AVX (256 bit), SSE2 (128 bit) and scalar double precision.
 *
 * A and B are n x n x n, element (i,j,k) lives at index (i*n + j)*n + k.
 * Per timestep:  B <= A + 0.125*(Di+Dj+Dk) on interior, then A <= B + ...
 * Boundary elements of both arrays are read-only (never written).
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp                  /* half-step counter at (%rsp) */

        /* defensive: nothing to do for tsteps < 1 or n < 3 */
        testq   %rdi, %rdi
        jle     .Lreturn
        cmpq    $3, %rsi
        jl      .Lreturn

        /* ---- long lived values ------------------------------------ */
        movq    %rdx, %rbx                 /* rbx = src base             */
        movq    %rcx, %rbp                 /* rbp = dst base             */
        movq    %rsi, %r8                  /* r8  = n                    */
        subq    $2, %rsi                   /* rsi = L = n-2              */
        salq    $3, %r8                    /* r8  = 8n                   */
        movq    %r8, %r12                  /* r12 = +8n   (j stride)     */
        movq    %r8, %r13
        negq    %r13                       /* r13 = -8n                  */
        leaq    2(%rsi), %rax              /* rax = n                    */
        imulq   %r8, %rax                  /* rax = 8n*n = 8n^2          */
        movq    %rax, %r14                 /* r14 = +8n^2 (i stride)     */
        movq    %rax, %r15
        negq    %r15                       /* r15 = -8n^2                */
        leaq    (%r8,%r8), %r9             /* r9  = 16n = 8n^2 - (n-2)*8n
                                              = plane jump (row n-1 -> row 1
                                                of the next plane)        */
        vmovapd .Lc0125(%rip), %ymm8       /* 0.125 x 4 lanes            */

        /* ---- timestep loop --------------------------------------- */
.Ltloop:
        movq    $2, (%rsp)                 /* two half-steps per step    */

.Lhalf:
        movq    %rbp, %r10
        subq    %rbx, %r10                 /* r10 = dst - src            */
        leaq    (%rbx,%r14), %r11
        addq    %r12, %r11                 /* r11 = &src[1][1][0]        */
        movq    %rsi, %rcx                 /* i counter = L              */

.Liloop:
        movq    %rsi, %rdx                 /* j counter = L              */

.Ljloop:
        leaq    8(%r11), %rax              /* rax = &src[i][j][1]        */

        /* ---- 4-wide vector loop ---------------------------------- */
        movq    %rsi, %r8
        shrq    $2, %r8                    /* r8 = L / 4                 */
        jz      .Ltail

.Lvloop:
        vmovupd (%rax),      %ymm0         /* centre (i,j,k)             */
        vmovupd -8(%rax),    %ymm1         /* (i,j,k-1)                  */
        vmovupd 8(%rax),     %ymm2         /* (i,j,k+1)                  */
        vmovupd (%rax,%r13), %ymm3         /* (i,j-1,k)                  */
        vmovupd (%rax,%r12), %ymm4         /* (i,j+1,k)                  */
        vmovupd (%rax,%r15), %ymm5         /* (i-1,j,k)                  */
        vmovupd (%rax,%r14), %ymm6         /* (i+1,j,k)                  */

        vaddpd  %ymm0, %ymm0, %ymm7        /* 2*C                        */
        vsubpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm6, %ymm6        /* D_i                        */
        vsubpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4        /* D_j                        */
        vsubpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2        /* D_k                        */
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm6, %ymm6        /* D_i + D_j + D_k            */
        vmulpd  %ymm8, %ymm6, %ymm6        /* 0.125 * (...)              */
        vaddpd  %ymm0, %ymm6, %ymm6        /* + C                        */
        vmovupd %ymm6, (%rax,%r10)         /* store                      */

        addq    $32, %rax
        decq    %r8
        jnz     .Lvloop

        /* ---- tail:  r8 = L & 3  elements ------------------------- */
.Ltail:
        movq    %rsi, %r8
        andq    $3, %r8
        jz      .Lrowdone
        cmpq    $2, %r8
        jb      .Lscalar                   /* exactly one element left   */

        /* two elements at once (SSE2 / 128 bit) */
        vmovupd (%rax),      %xmm0
        vmovupd -8(%rax),    %xmm1
        vmovupd 8(%rax),     %xmm2
        vmovupd (%rax,%r13), %xmm3
        vmovupd (%rax,%r12), %xmm4
        vmovupd (%rax,%r15), %xmm5
        vmovupd (%rax,%r14), %xmm6

        vaddpd  %xmm0, %xmm0, %xmm7
        vsubpd  %xmm7, %xmm6, %xmm6
        vaddpd  %xmm5, %xmm6, %xmm6
        vsubpd  %xmm7, %xmm4, %xmm4
        vaddpd  %xmm3, %xmm4, %xmm4
        vsubpd  %xmm7, %xmm2, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm2
        vaddpd  %xmm4, %xmm6, %xmm6
        vaddpd  %xmm2, %xmm6, %xmm6
        vmulpd  %xmm8, %xmm6, %xmm6
        vaddpd  %xmm0, %xmm6, %xmm6
        vmovupd %xmm6, (%rax,%r10)

        cmpq    $2, %r8
        je      .Lrowdone
        addq    $16, %rax                  /* three elements: one to go  */

        /* single element (scalar double) */
.Lscalar:
        vmovsd  (%rax),      %xmm0
        vmovsd  -8(%rax),    %xmm1
        vmovsd  8(%rax),     %xmm2
        vmovsd  (%rax,%r13), %xmm3
        vmovsd  (%rax,%r12), %xmm4
        vmovsd  (%rax,%r15), %xmm5
        vmovsd  (%rax,%r14), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7        /* 2*C                        */
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6        /* D_i                        */
        vsubsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4        /* D_j                        */
        vsubsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2        /* D_k                        */
        vaddsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6        /* sum                        */
        vmulsd  %xmm8, %xmm6, %xmm6        /* 0.125 * sum  (low lane of
                                              ymm8 is 0.125 too)        */
        vaddsd  %xmm0, %xmm6, %xmm6        /* + C                        */
        vmovsd  %xmm6, (%rax,%r10)

.Lrowdone:
        addq    %r12, %r11                 /* next j row                 */
        decq    %rdx
        jnz     .Ljloop

        addq    %r9, %r11                  /* next i plane, j = 1        */
        decq    %rcx
        jnz     .Liloop

        /* half step done: swap source and destination arrays */
        movq    %rbx, %r8
        movq    %rbp, %rbx
        movq    %r8, %rbp

        decq    (%rsp)                     /* half-step counter          */
        jnz     .Lhalf

        decq    %rdi                       /* timesteps                  */
        jnz     .Ltloop

.Lreturn:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.Lc0125:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125

        .section .note.GNU-stack,"",@progbits
