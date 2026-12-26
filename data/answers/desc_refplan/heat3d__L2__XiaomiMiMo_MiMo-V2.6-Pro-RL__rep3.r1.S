/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 *
 * A and B are n x n x n arrays, last index (k) fastest:
 *     element (i,j,k) is at base[(i*n + j)*n + k] = base + 8*i*n*n + 8*j*n + 8*k
 *
 * Each full step is
 *     B = A + 0.125*(D_i A + D_j A + D_k A)
 *     A = B + 0.125*(D_i B + D_j B + D_k B)
 * so 2*tsteps "half-steps" are run, swapping the source and the
 * destination base pointers after every one.  Only interior points
 * 1 <= i,j,k <= n-2 are written; boundary elements are untouched.
 *
 * Register map
 *   rdi = remaining half-steps (2*tsteps)
 *   rsi = 8*n       (byte offset of one step in j)
 *   r8  = n - 2     (upper loop bound for i, j and k)
 *   r15 = 8*n*n     (byte offset of one step in i)
 *   rdx = source base, rcx = destination base (swapped each half-step)
 *   rax = &src[i][j][0], r14 = &dst[i][j][0]
 *   rbx = &src[i-1][j][0], rbp = &src[i+1][j][0]
 *   r12 = &src[i][j-1][0], r13 = &src[i][j+1][0]
 *   r10 = i counter, r9 = j counter, r11 = k+3 (vector part) / k (tail)
 *   ymm15 = 0.125 broadcast, ymm/xmm0..7 = temporaries
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    -2(%rsi), %r8            /* r8  = n - 2                  */
        movq    %rsi, %r15
        shlq    $3, %r15                 /* 8*n                          */
        imulq   %rsi, %r15               /* r15 = 8*n*n (i-plane stride) */
        shlq    $3, %rsi                 /* rsi = 8*n   (j-line  stride) */

        addq    %rdi, %rdi               /* 2 * tsteps half-steps        */
        vbroadcastsd .LC0(%rip), %ymm15  /* ymm15 = 0.125 x 4            */

half_step:
        /* one half-step: read from (rdx), write to (rcx) */
        movq    %rdx, %rax
        addq    %r15, %rax               /* (1, 0, 0)                    */
        addq    %rsi, %rax               /* (1, 1, 0)                    */
        movq    %r8, %r10                /* i counter = n-2              */

i_loop:
        movq    %r8, %r9                 /* j counter = n-2              */

j_loop:
        /* neighbours of the current line */
        movq    %rax, %rbx
        subq    %r15, %rbx               /* (i-1, j, 0)                  */
        leaq    (%rax,%r15), %rbp        /* (i+1, j, 0)                  */
        movq    %rax, %r12
        subq    %rsi, %r12               /* (i, j-1, 0)                  */
        leaq    (%rax,%rsi), %r13        /* (i, j+1, 0)                  */
        movq    %rcx, %r14
        addq    %rax, %r14
        subq    %rdx, %r14               /* destination line (i, j, 0)   */

        /* vector part: r11 = k+3, group of 4 valid while k+3 <= n-2 */
        movq    $4, %r11                 /* k = 1  ->  r11 = 4           */
        cmpq    %r8, %r11
        jg      scalar_setup

vector_loop:                            /* r11 = k+3                    */
        /* addresses: base + 8*(r11-3) = c, -16 -> k+1, -32 -> k-1      */
        vmovupd  -24(%rax,%r11,8), %ymm0    /* c                         */
        vmovupd  -24(%rbp,%r11,8), %ymm2    /* A[i+1][j][k..k+3]         */
        vmovupd  -24(%rbx,%r11,8), %ymm3    /* A[i-1][j][k..k+3]         */
        vmovupd  -24(%r13,%r11,8), %ymm4    /* A[i][j+1][k..k+3]         */
        vmovupd  -24(%r12,%r11,8), %ymm5    /* A[i][j-1][k..k+3]         */
        vmovupd  -16(%rax,%r11,8), %ymm6    /* A[i][j][k+1..k+4]         */
        vmovupd  -32(%rax,%r11,8), %ymm7    /* A[i][j][k-1..k+2]         */

        vaddpd   %ymm0, %ymm0, %ymm1        /* 2*c                       */

        /* d_i = A[i+1] - 2c + A[i-1]                                   */
        vsubpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm3, %ymm2, %ymm2
        /* d_j = A[j+1] - 2c + A[j-1]                                   */
        vsubpd   %ymm1, %ymm4, %ymm4
        vaddpd   %ymm5, %ymm4, %ymm4
        /* d_k = A[k+1] - 2c + A[k-1]                                   */
        vsubpd   %ymm1, %ymm6, %ymm6
        vaddpd   %ymm7, %ymm6, %ymm6

        /* s = (d_i + d_j) + d_k                                        */
        vaddpd   %ymm4, %ymm2, %ymm2
        vaddpd   %ymm6, %ymm2, %ymm2
        /* c + 0.125 * s                                                */
        vmulpd   %ymm15, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vmovupd  %ymm0, -24(%r14,%r11,8)

        addq     $4, %r11
        cmpq     %r8, %r11                /* k+3 <= n-2 ?                */
        jle      vector_loop

scalar_setup:
        leaq     -3(%r11), %r11           /* first unprocessed k         */
        cmpq     %r8, %r11                /* k <= n-2 ?                  */
        jg       line_done

scalar_loop:                             /* r11 = k                     */
        vmovsd   (%rax,%r11,8), %xmm0     /* c                           */
        vaddsd   %xmm0, %xmm0, %xmm1      /* 2*c                         */

        vmovsd   (%rbp,%r11,8), %xmm2     /* A[i+1][j][k]                */
        vsubsd   %xmm1, %xmm2, %xmm2
        vmovsd   (%rbx,%r11,8), %xmm3     /* A[i-1][j][k]                */
        vaddsd   %xmm3, %xmm2, %xmm2      /* d_i                         */

        vmovsd   (%r13,%r11,8), %xmm4     /* A[i][j+1][k]                */
        vsubsd   %xmm1, %xmm4, %xmm4
        vmovsd   (%r12,%r11,8), %xmm5     /* A[i][j-1][k]                */
        vaddsd   %xmm5, %xmm4, %xmm4      /* d_j                         */

        vmovsd   8(%rax,%r11,8), %xmm6    /* A[i][j][k+1]                */
        vsubsd   %xmm1, %xmm6, %xmm6
        vmovsd   -8(%rax,%r11,8), %xmm7   /* A[i][j][k-1]                */
        vaddsd   %xmm7, %xmm6, %xmm6      /* d_k                         */

        vaddsd   %xmm4, %xmm2, %xmm2      /* d_i + d_j                   */
        vaddsd   %xmm6, %xmm2, %xmm2      /* (d_i+d_j) + d_k             */
        vmulsd   %xmm15, %xmm2, %xmm2     /* 0.125 * s                   */
        vaddsd   %xmm2, %xmm0, %xmm0      /* c + 0.125 * s               */
        vmovsd   %xmm0, (%r14,%r11,8)

        incq     %r11
        cmpq     %r8, %r11                /* k <= n-2 ?                  */
        jle      scalar_loop

line_done:
        addq     %rsi, %rax               /* next j line                 */
        decq     %r9
        jnz      j_loop

        /* after the j loop rax is at (i, n-1, 0); adding 2*8*n lands on
         * (i+1, 1, 0) because 8*((i*n + n-1)*n) + 16n = 8*((i+1)*n + 1)*n  */
        leaq     (%rax,%rsi,2), %rax
        decq     %r10
        jnz      i_loop

        xchgq    %rdx, %rcx               /* swap source / destination   */
        decq     %rdi
        jnz      half_step

        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
