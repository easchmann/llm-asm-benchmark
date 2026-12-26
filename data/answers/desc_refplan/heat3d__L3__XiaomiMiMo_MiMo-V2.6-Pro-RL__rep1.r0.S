        .text
        .globl  heat3d
        .type   heat3d, @function

/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * (i,j,k) in A / B is at offset 8*((i*n + j)*n + k).
 * Each half step:  dst(i,j,k) = src(i,j,k) + 0.125*( src(i-1,j,k) + src(i+1,j,k)
 *                                                   + src(i,j-1,k) + src(i,j+1,k)
 *                                                   + src(i,j,k-1) + src(i,j,k+1)
 *                                                   - 6*src(i,j,k) )
 * for 1 <= i,j,k <= n-2.  The roles of A and B are swapped after every
 * half step; there are 2*tsteps half steps in total.
 *
 * Registers:
 *   rdi      half-steps remaining (2*tsteps)
 *   rsi      n                    (used as scaled index for 8*n)
 *   rdx      current source base
 *   rcx      current destination base
 *   r15      8*n*n  (bytes per i plane)
 *   r8,r9    remaining i / j iterations (n-2 each)
 *   r10      8*k (byte offset into the current line)
 *   r11      k-loop end offset (8*n-32 for the vector part, 8*n-8 for
 *            the scalar tail; restored after every line)
 *   rax      src   line (i,  j  ,0)      rbx  src line (i-1,j,0)
 *   r12      src   line (i,  j-1,0)      rbp  src line (i+1,j,0)
 *   r13      src   line (i,  j+1,0)
 *   r14      dst   line (i,  j  ,0)
 *   ymm15    0.125 broadcast (xmm15 is the same value for the scalar part)
 */

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        addq    %rdi, %rdi              /* half steps = 2 * tsteps        */
        movq    %rsi, %r15
        imulq   %rsi, %r15              /* r15 = n * n                    */
        shlq    $3, %r15                /* r15 = 8*n*n = bytes per i plane */
        vbroadcastsd .LC0(%rip), %ymm15 /* ymm15 = 0.125 * 4              */
        leaq    (,%rsi,8), %r11         /* r11 = 8*n                      */
        subq    $32, %r11               /* r11 = 8*n - 32 (vector k end)  */

.Lhalf:
        testq   %rdi, %rdi
        jz      .Ldone
        decq    %rdi

        /* Pointers for the first interior line (i,j) = (1,1).            */
        leaq    (%rdx,%r15), %rax       /* src (1,0,0)                    */
        movq    %rax, %r12              /* src (1,0,0)  -> (i,j-1,0)      */
        leaq    (%rax,%rsi,8), %rax     /* src (1,1,0)  -> (i,  j ,0)     */
        leaq    (%rax,%rsi,8), %r13     /* src (1,2,0)  -> (i,j+1,0)      */
        leaq    (%rdx,%rsi,8), %rbx     /* src (0,1,0)  -> (i-1,j,0)      */
        leaq    (%rax,%r15), %rbp       /* src (2,1,0)  -> (i+1,j,0)      */
        leaq    (%rcx,%r15), %r14       /* dst (1,0,0)                    */
        leaq    (%r14,%rsi,8), %r14     /* dst (1,1,0)  -> (i,  j ,0)     */

        leaq    -2(%rsi), %r8           /* i iterations = n-2             */
.Li:
        leaq    -2(%rsi), %r9           /* j iterations = n-2             */
.Lj:
        movl    $8, %r10d               /* r10 = 8*k, k = 1               */

        /* ---- vector part: k = 1, 5, 9, ... while k <= n-5 ------------- */
.Lvec:
        cmpq    %r11, %r10              /* r10 < 8*n-32  <=>  k <= n-5    */
        jge     .Lscalar

        vmovupd (%rax,%r10), %ymm0      /* c = src(i,j,k)                 */
        vaddpd  %ymm0, %ymm0, %ymm7     /* 2c                             */
        vmovupd (%rbx,%r10), %ymm1      /* src(i-1,j,k)                   */
        vmovupd (%rbp,%r10), %ymm2      /* src(i+1,j,k)                   */
        vsubpd  %ymm7, %ymm2, %ymm8     /* i+1 - 2c                       */
        vaddpd  %ymm1, %ymm8, %ymm8     /* d_i = i+1 - 2c + i-1           */
        vmovupd (%r12,%r10), %ymm3      /* src(i,j-1,k)                   */
        vmovupd (%r13,%r10), %ymm4      /* src(i,j+1,k)                   */
        vsubpd  %ymm7, %ymm4, %ymm9
        vaddpd  %ymm3, %ymm9, %ymm9     /* d_j                            */
        vmovupd -8(%rax,%r10), %ymm5    /* src(i,j,k-1)                   */
        vmovupd  8(%rax,%r10), %ymm6    /* src(i,j,k+1)                   */
        vsubpd  %ymm7, %ymm6, %ymm10
        vaddpd  %ymm5, %ymm10, %ymm10   /* d_k                            */
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm10, %ymm8, %ymm8    /* d_i + d_j + d_k                */
        vmulpd  %ymm15, %ymm8, %ymm8    /* * 0.125                        */
        vaddpd  %ymm8, %ymm0, %ymm0     /* + c                            */
        vmovupd %ymm0, (%r14,%r10)      /* dst(i,j,k..k+3)                */
        addq    $32, %r10
        jmp     .Lvec

        /* ---- scalar tail: the remaining interior k -------------------- */
.Lscalar:
        addq    $24, %r11               /* r11 = 8*n-8  (k end)           */
.Lscal:
        cmpq    %r11, %r10              /* r10 < 8*n-8  <=>  k <= n-2     */
        jge     .Lkdone

        vmovsd  (%rax,%r10), %xmm0      /* c                              */
        vaddsd  %xmm0, %xmm0, %xmm7     /* 2c                             */
        vmovsd  (%rbx,%r10), %xmm1
        vmovsd  (%rbp,%r10), %xmm2
        vsubsd  %xmm7, %xmm2, %xmm8
        vaddsd  %xmm1, %xmm8, %xmm8     /* d_i                            */
        vmovsd  (%r12,%r10), %xmm3
        vmovsd  (%r13,%r10), %xmm4
        vsubsd  %xmm7, %xmm4, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9     /* d_j                            */
        vmovsd  -8(%rax,%r10), %xmm5
        vmovsd   8(%rax,%r10), %xmm6
        vsubsd  %xmm7, %xmm6, %xmm10
        vaddsd  %xmm5, %xmm10, %xmm10   /* d_k                            */
        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm10, %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8    /* * 0.125                        */
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%r10)
        addq    $8, %r10
        jmp     .Lscal

.Lkdone:
        subq    $24, %r11               /* restore r11 = 8*n-32           */

        /* next j: r12 becomes the old rax, all pointers move by 8*n      */
        movq    %rax, %r12
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rax,%rsi,8), %r13     /* r13 = new rax + 8*n            */
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%rbp,%rsi,8), %rbp
        leaq    (%r14,%rsi,8), %r14
        decq    %r9
        jnz     .Lj

        /* next i: every pointer moves by 16*n (see plan)                 */
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%rbp,%rsi,8), %rbp
        leaq    (%rbp,%rsi,8), %rbp
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r13,%rsi,8), %r13
        leaq    (%r13,%rsi,8), %r13
        leaq    (%r14,%rsi,8), %r14
        leaq    (%r14,%rsi,8), %r14
        decq    %r8
        jnz     .Li

        xchg    %rdx, %rcx              /* swap source and destination    */
        jmp     .Lhalf

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .section .rodata
        .p2align 3
.LC0:
        .double 0.125
