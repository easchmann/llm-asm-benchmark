/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 * AVX (256-bit) for the vector part along k, VEX-encoded SSE2 for the
 * scalar tail.  A/B are n x n x n, last index fastest (k).
 *
 * Each step does  B = A + 0.125*(D_i A + D_j A + D_k A)  and then the
 * same update from B back into A, so 2*tsteps half-steps are run; the
 * source/destination roles are swapped after every half-step.
 * Only interior points 1 <= i,j,k <= n-2 are written.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    -2(%rsi), %r8            /* r8  = n - 2                */
        movq    %rsi, %r15
        shlq    $3, %r15                 /* 8*n                        */
        imulq   %rsi, %r15               /* r15 = 8*n*n (i-plane stride) */
        shlq    $3, %rsi                 /* rsi = 8*n  (j-line  stride) */

        subq    %rdx, %rcx               /* rcx = B - A                */
        xchgq   %rdx, %rcx               /* rcx = A (source base)      */
                                         /* rdx = B - A (dst-src off.) */

        addq    %rdi, %rdi               /* 2 * tsteps half-steps      */
        vbroadcastsd .LC0(%rip), %ymm15  /* 0.125                      */

half_step:
        /* rdi: remaining half steps, rcx: source base, rdx: dest offset */
        leaq    (%rcx,%r15), %rax
        addq    %rsi, %rax               /* source line (1,1,0)        */
        movq    %r8, %r10                /* i counter = n-2            */
i_loop:
        movq    %r8, %r9                 /* j counter = n-2            */
j_loop:
        /* the source line bases around (i,j) */
        movq    %rax, %rbx
        subq    %r15, %rbx               /* (i-1, j, 0)                */
        leaq    (%rax,%r15), %rbp        /* (i+1, j, 0)                */
        movq    %rax, %r12
        subq    %rsi, %r12               /* (i, j-1, 0)                */
        leaq    (%rax,%rsi), %r13        /* (i, j+1, 0)                */
        leaq    (%rax,%rdx), %r14        /* destination line (i,j,0)   */

        /* K loop: r11 holds t = k+3 inside the vector part, k inside
         * the scalar tail.  A group of four needs k+3 <= n-2.          */
        movq    $4, %r11                 /* k = 1  ->  t = 4           */
        cmpq    %r8, %r11
        jg      scalar_setup
vector_loop:                            /* r11 = t = k+3              */
        /* c = A[i][j][k..k+3]  (vector base at -24 = 8*(t-3))         */
        vmovupd -24(%rax,%r11,8), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1      /* 2*c                        */

        /* d_i = (i+1) - 2c + (i-1)                                    */
        vsubpd  %ymm1, -24(%rbp,%r11,8), %ymm2
        vaddpd  -24(%rbx,%r11,8), %ymm2, %ymm2
        /* d_j = (j+1) - 2c + (j-1)                                    */
        vsubpd  %ymm1, -24(%r13,%r11,8), %ymm3
        vaddpd  -24(%r12,%r11,8), %ymm3, %ymm3
        /* d_k = (k+1) - 2c + (k-1)  (vectors at -16 / -32)            */
        vsubpd  %ymm1, -16(%rax,%r11,8), %ymm4
        vaddpd  -32(%rax,%r11,8), %ymm4, %ymm4

        vaddpd  %ymm3, %ymm2, %ymm5      /* d_i + d_j                  */
        vaddpd  %ymm4, %ymm5, %ymm5      /* (d_i + d_j) + d_k          */
        vmulpd  %ymm15, %ymm5, %ymm5     /* 0.125 * s                  */
        vaddpd  %ymm0, %ymm5, %ymm5      /* c + 0.125 * s              */
        vmovupd %ymm5, -24(%r14,%r11,8)

        addq    $4, %r11
        cmpq    %r8, %r11                /* k+3 <= n-2 ?               */
        jle     vector_loop

scalar_setup:
        leaq    -3(%r11), %r11           /* first unprocessed k        */
        cmpq    %r8, %r11                /* k <= n-2 ?                 */
        jg      line_done
scalar_loop:                            /* r11 = k                    */
        vmovsd  (%rax,%r11,8), %xmm0     /* c                          */
        vaddsd  %xmm0, %xmm0, %xmm1      /* 2*c                        */

        vsubsd  %xmm1, (%rbp,%r11,8), %xmm2
        vaddsd  (%rbx,%r11,8), %xmm2, %xmm2         /* d_i             */
        vsubsd  %xmm1, (%r13,%r11,8), %xmm3
        vaddsd  (%r12,%r11,8), %xmm3, %xmm3         /* d_j             */
        vsubsd  %xmm1, 8(%rax,%r11,8), %xmm4
        vaddsd  -8(%rax,%r11,8), %xmm4, %xmm4       /* d_k             */

        vaddsd  %xmm3, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%r11,8)

        incq    %r11
        cmpq    %r8, %r11                /* k <= n-2 ?                 */
        jle     scalar_loop

line_done:
        addq    %rsi, %rax               /* next j line                */
        decq    %r9
        jnz     j_loop

        /* after the j loop the line is at j = n-1; two more line
         * strides land on (i+1, 1, 0): 8*n*n - (n-2)*8*n = 2*8*n      */
        leaq    (%rax,%rsi,2), %rax
        decq    %r10
        jnz     i_loop

        addq    %rdx, %rcx               /* source base := old target  */
        negq    %rdx                     /* swap source/target roles   */
        decq    %rdi
        jnz     half_step

        vzeroupper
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
.LC0:
        .double 0.125
