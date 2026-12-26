/*  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  A, B : n x n x n, element (i,j,k) at ((i*n + j)*n + k), k fastest.
 *  2*tsteps half-steps; half-step 1 : A -> B, half-step 2 : B -> A, ...
 *  only interior points (1 <= i,j,k <= n-2) are written.
 *
 * registers:
 *   rdi  remaining half-steps, rsi n, rdx source base, rcx dest base
 *   r15  plane stride 8*n*n        r8 i, r9 j, r10 k / scratch, r11 bound / scratch
 *   rax  source line (i,j)         r14 dest line (i,j)
 *   rbx  source line (i-1,j)       rbp  source line (i+1,j)
 *   r12  source line (i,j-1)       r13  source line (i,j+1)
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

        /* ymm15 = 0.125 in all four lanes (scalar path uses xmm15) */
        vbroadcastsd .LC0(%rip), %ymm15

        /* r15 = 8*n*n : bytes per i-plane */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        shlq    $3, %r15

        /* 2*tsteps half steps */
        leaq    (%rdi,%rdi), %rdi

half_loop:
        movq    $1, %r8                     /* i = 1 */
i_loop:
        movq    $1, %r9                     /* j = 1 */

        /* r10 = byte offset of (i,1,0) = i*planeStride + rowStride */
        movq    %r8, %r10
        imulq   %r15, %r10
        leaq    (,%rsi,8), %r11             /* rowStride = 8*n */
        addq    %r11, %r10

        leaq    (%rdx,%r10), %rax           /* src line (i,1)   */
        leaq    (%rcx,%r10), %r14           /* dst line (i,1)   */
        leaq    (%rax,%r15), %rbp           /* src line (i+1,1) */
        movq    %rax, %rbx
        subq    %r15, %rbx                  /* src line (i-1,1) */

j_body:
        leaq    (,%rsi,8), %r11             /* rowStride */
        leaq    (%rax,%r11), %r13           /* src line (i,j+1) */
        movq    %rax, %r12
        subq    %r11, %r12                  /* src line (i,j-1) */

        /* vector end = 1 + ((n-2) & -4) */
        leaq    -2(%rsi), %r11
        andq    $-4, %r11
        incq    %r11
        movq    $1, %r10                    /* k = 1 */
        cmpq    %r11, %r10
        jae     tail_prep

        .p2align 4
vtop:
        vmovupd (%rax,%r10,8), %ymm0        /* c  = A(i,j,k)   */
        vaddpd  %ymm0, %ymm0, %ymm1         /* 2c              */
        vmovupd 8(%rax,%r10,8), %ymm2       /* A(i,j,k+1)      */
        vmovupd -8(%rax,%r10,8), %ymm3      /* A(i,j,k-1)      */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2         /* d_k             */
        vmulpd  %ymm15, %ymm2, %ymm2        /* t3 = 0.125*d_k  */

        vmovupd (%rbp,%r10,8), %ymm3        /* A(i+1,j,k)      */
        vmovupd (%rbx,%r10,8), %ymm4        /* A(i-1,j,k)      */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* d_i             */
        vmulpd  %ymm15, %ymm3, %ymm3        /* t1              */

        vmovupd (%r13,%r10,8), %ymm4        /* A(i,j+1,k)      */
        vmovupd (%r12,%r10,8), %ymm5        /* A(i,j-1,k)      */
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  %ymm5, %ymm4, %ymm4         /* d_j             */
        vmulpd  %ymm15, %ymm4, %ymm4        /* t2              */

        /* ((t1 + t2) + t3) + c */
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      vtop

tail_prep:
        /* tail count = (n-1) - vectorEnd, k starts at vectorEnd */
        movq    %r10, %r11
        negq    %r11
        leaq    -1(%r11,%rsi), %r11
        testq   %r11, %r11
        jz      k_done

        .p2align 4
s_top:
        vmovsd  (%rax,%r10,8), %xmm0        /* c               */
        vaddsd  %xmm0, %xmm0, %xmm1         /* 2c              */
        vmovsd  8(%rax,%r10,8), %xmm2
        vmovsd  -8(%rax,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2         /* d_k             */
        vmulsd  %xmm15, %xmm2, %xmm2        /* t3              */

        vmovsd  (%rbp,%r10,8), %xmm3
        vmovsd  (%rbx,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3         /* d_i             */
        vmulsd  %xmm15, %xmm3, %xmm3        /* t1              */

        vmovsd  (%r13,%r10,8), %xmm4
        vmovsd  (%r12,%r10,8), %xmm5
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm5, %xmm4, %xmm4         /* d_j             */
        vmulsd  %xmm15, %xmm4, %xmm4        /* t2              */

        /* ((t1 + t2) + t3) + c */
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r14,%r10,8)

        incq    %r10
        decq    %r11
        jnz     s_top

k_done:
        /* next j : advance the four j-independent line pointers by one row */
        leaq    (,%rsi,8), %r10
        addq    %r10, %rax
        addq    %r10, %rbx
        addq    %r10, %rbp
        addq    %r10, %r14

        incq    %r9
        leaq    1(%r9), %r10                /* continue iff j <= n-2 */
        cmpq    %rsi, %r10
        jb      j_body

        incq    %r8
        leaq    1(%r8), %r10                /* continue iff i <= n-2 */
        cmpq    %rsi, %r10
        jb      i_loop

        xchgq   %rcx, %rdx                  /* swap source and dest */
        decq    %rdi
        jnz     half_loop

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
        .align  32
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
