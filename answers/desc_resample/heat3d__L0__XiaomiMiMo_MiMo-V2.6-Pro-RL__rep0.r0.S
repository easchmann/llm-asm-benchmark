        /*
         *  void heat3d(long tsteps, long n, double *A, double *B)
         *
         *  System V AMD64 ABI:
         *    %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
         *
         *  Element (i,j,k) lives at ((i*n + j)*n + k), i.e.
         *    jstride =   n*8 bytes
         *    istride = n*n*8 bytes
         *    kstride =       8 bytes
         *
         * Register map held for the whole call:
         *   %rbx      : base pointer of the source array of the current pass
         *   %rbp      : base pointer of the destination array of the current pass
         *               (%rbx and %rbp are exchanged after every pass)
         *   %r12      : +jstride =   n*8
         *   %r13      : -jstride =  -n*8
         *   %r14      : +istride = n*n*8
         *   %r15      : -istride =-n*n*8
         *   0(%rsp)   : remaining number of time steps
         *   8(%rsp)   : n-2   (number of interior points along each axis)
         *   %ymm15    : 0.125 broadcast over the four double lanes
         *
         * Only AVX / vector-SSE encodings are used (no AVX-512, no calls).
         */

        .text
        .p2align 4,,15

        /*
         * STAGE : one complete sweep  dst = stencil(src)  over the interior.
         *         On entry %rbx = src base, %rbp = dst base.
         *         Terminates with  xchgq %rbx,%rbp  so that the next STAGE
         *         automatically runs in the opposite direction.
         *
         * Inside a sweep:
         *   %r8  = &src[i][j][k] of the slowest lane handled so far (starts at k=1)
         *   %r9  = &dst[i][j][k]
         *   %r10 = i counter, %r11 = j counter
         *   %rax / %rcx = element counters of the k loops
         */
        .macro  STAGE
            /* first interior point (i=1,j=1,k=1) */
            leaq    8(%rbx,%r14), %r8
            leaq    (%r8,%r12), %r8
            leaq    8(%rbp,%r14), %r9
            leaq    (%r9,%r12), %r9

            movq    8(%rsp), %r10            /* i counter = n-2 */
.Li\@:
            movq    8(%rsp), %r11            /* j counter = n-2 */
.Lj\@:
            /* ---------- vector part: 4 k's at a time ---------- */
            movq    8(%rsp), %rax
            movq    %rax, %rcx
            andq    $-4, %rcx                /* k vector element count (multiple of 4) */
            je      .Ls\@
.Lv\@:
            vmovupd (%r8), %ymm0             /* a(i,j,k..k+3)      */
            vmovupd -8(%r8), %ymm1           /* a(i,j,k-1..k+2)    */
            vmovupd 8(%r8), %ymm2            /* a(i,j,k+1..k+4)    */
            vmovupd (%r8,%r12), %ymm3        /* a(i,j+1,k..k+3)    */
            vmovupd (%r8,%r13), %ymm4        /* a(i,j-1,k..k+3)    */
            vmovupd (%r8,%r14), %ymm5        /* a(i+1,j,k..k+3)    */
            vmovupd (%r8,%r15), %ymm6        /* a(i-1,j,k..k+3)    */

            vaddpd  %ymm0, %ymm0, %ymm7              /* 2 * a(i,j,k) */

            /* 0.125 * ((a(i+1,j,k) - 2a(i,j,k)) + a(i-1,j,k)) */
            vsubpd  %ymm7, %ymm5, %ymm8
            vaddpd  %ymm6, %ymm8, %ymm8
            vmulpd  %ymm15, %ymm8, %ymm8

            /* 0.125 * ((a(i,j+1,k) - 2a(i,j,k)) + a(i,j-1,k)) */
            vsubpd  %ymm7, %ymm3, %ymm9
            vaddpd  %ymm4, %ymm9, %ymm9
            vmulpd  %ymm15, %ymm9, %ymm9

            /* 0.125 * ((a(i,j,k+1) - 2a(i,j,k)) + a(i,j,k-1)) */
            vsubpd  %ymm7, %ymm2, %ymm10
            vaddpd  %ymm1, %ymm10, %ymm10
            vmulpd  %ymm15, %ymm10, %ymm10

            /* ((t_i + t_j) + t_k) + a(i,j,k)  -- same order as the C */
            vaddpd  %ymm9, %ymm8, %ymm8
            vaddpd  %ymm10, %ymm8, %ymm8
            vaddpd  %ymm0, %ymm8, %ymm8

            vmovupd %ymm8, (%r9)

            addq    $32, %r8
            addq    $32, %r9
            subq    $4, %rcx
            jnz     .Lv\@

            /* ---------- scalar tail: 0..3 remaining k's ---------- */
.Ls\@:
            movq    8(%rsp), %rax
            andl    $3, %eax                 /* (n-2) & 3 */
            je      .Lr\@
.Lsl\@:
            vmovsd  (%r8), %xmm0            /* a(i,j,k)   */
            vmovsd  -8(%r8), %xmm1          /* a(i,j,k-1) */
            vmovsd  8(%r8), %xmm2           /* a(i,j,k+1) */
            vmovsd  (%r8,%r12), %xmm3       /* a(i,j+1,k) */
            vmovsd  (%r8,%r13), %xmm4       /* a(i,j-1,k) */
            vmovsd  (%r8,%r14), %xmm5       /* a(i+1,j,k) */
            vmovsd  (%r8,%r15), %xmm6       /* a(i-1,j,k) */

            vaddsd  %xmm0, %xmm0, %xmm7

            vsubsd  %xmm7, %xmm5, %xmm8
            vaddsd  %xmm6, %xmm8, %xmm8
            vmulsd  %xmm15, %xmm8, %xmm8

            vsubsd  %xmm7, %xmm3, %xmm9
            vaddsd  %xmm4, %xmm9, %xmm9
            vmulsd  %xmm15, %xmm9, %xmm9

            vsubsd  %xmm7, %xmm2, %xmm10
            vaddsd  %xmm1, %xmm10, %xmm10
            vmulsd  %xmm15, %xmm10, %xmm10

            vaddsd  %xmm9, %xmm8, %xmm8
            vaddsd  %xmm10, %xmm8, %xmm8
            vaddsd  %xmm0, %xmm8, %xmm8
            vmovsd  %xmm8, (%r9)

            addq    $8, %r8
            addq    $8, %r9
            decq    %rax
            jnz     .Lsl\@

            /* finished one (i,j) row: jump to (i,j+1,1) */
.Lr\@:
            addq    $16, %r8
            addq    $16, %r9
            decq    %r11
            jnz     .Lj\@

            /* finished one (i,*) sheet: jump to (i+1,1,1) */
            leaq    (%r8,%r12,2), %r8
            leaq    (%r9,%r12,2), %r9
            decq    %r10
            jnz     .Li\@

            /* prepare for the pass in the opposite direction */
            xchgq   %rbx, %rbp
        .endm


        .globl  heat3d
        .type   heat3d,@function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        testq   %rdi, %rdi
        jle     .Lend

        movq    %rdi, 0(%rsp)               /* tsteps */
        leaq    -2(%rsi), %rax
        movq    %rax, 8(%rsp)               /* n-2 */

        movq    %rdx, %rbx                  /* A */
        movq    %rcx, %rbp                  /* B */

        movq    %rsi, %rax
        salq    $3, %rax                    /* n*8 */
        movq    %rax, %r12                  /* +jstride */
        negq    %rax
        movq    %rax, %r13                  /* -jstride */

        movq    %rsi, %rax
        imulq   %rsi, %rax
        salq    $3, %rax                    /* n*n*8 */
        movq    %rax, %r14                  /* +istride */
        negq    %rax
        movq    %rax, %r15                  /* -istride */

        vbroadcastsd .LC0(%rip), %ymm15     /* 0.125 */

.Ltloop:
        STAGE                              /* A -> B */
        STAGE                              /* B -> A (roles swapped inside STAGE) */
        decq    0(%rsp)
        jnz     .Ltloop

        vzeroupper

.Lend:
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
        .align  8
.LC0:
        .double 0.125
