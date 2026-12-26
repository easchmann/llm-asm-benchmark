/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  Layout: element (i,j,k) is at index (i*n + j)*n + k, k is the fastest index.
 *
 *  The whole job is done as 2*tsteps "half-steps"; after each half-step the
 *  role of source and destination is swapped (A->B, then B->A, ...).  Only the
 *  interior points 1 <= i,j,k <= n-2 are stored.
 *
 *  Registers:
 *    rdi = number of remaining half-steps (2 * tsteps)
 *    rsi = n
 *    rdx = source array, rcx = destination array (swapped each half-step)
 *    r15 = 8*n*n (size of one i-plane in bytes)
 *    r8  = i,  r9 = j,  r10 = k,  r11 = loop bound
 *    rax = &src(i,j,0), r14 = &dst(i,j,0)
 *    rbx = &src(i-1,j,0), rbp = &src(i+1,j,0)
 *    r12 = &src(i,j-1,0), r13 = &src(i,j+1,0)
 *    ymm15 / xmm15 = 0.125 in all lanes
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

        addq    %rdi, %rdi              /* rdi = 2 * tsteps half-steps */
        movq    %rsi, %r15
        shlq    $3, %r15                /* 8 * n */
        imulq   %rsi, %r15              /* 8 * n * n : bytes per i-plane */
        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in every lane */

/* ---------------- one half-step:  rdx = source, rcx = destination -------- */
.Lhalf:
        movq    $1, %r8                 /* i = 1 */
        movq    %rdx, %rax
        addq    %r15, %rax              /* &src(1,0,0) */
        movq    %rcx, %r14
        addq    %r15, %r14              /* &dst(1,0,0) */

.Li:
        leaq    (%rax,%rsi,8), %rax     /* &src(i,1,0) */
        leaq    (%r14,%rsi,8), %r14     /* &dst(i,1,0) */
        movq    $1, %r9                 /* j = 1 */

.Lj:
        leaq    0(,%rsi,8), %r10        /* r10 = 8 * n */
        movq    %rax, %rbx
        subq    %r15, %rbx              /* &src(i-1,j,0) */
        leaq    (%rax,%r15), %rbp       /* &src(i+1,j,0) */
        movq    %rax, %r12
        subq    %r10, %r12              /* &src(i,j-1,0) */
        leaq    (%rax,%r10), %r13       /* &src(i,j+1,0) */

        movq    $1, %r10                /* k = 1 */
        leaq    -2(%rsi), %r11
        andq    $-4, %r11
        incq    %r11                    /* 1 + ((n-2) & ~3) */
        cmpq    %r11, %r10
        jge     .Lvec_done

/* ---- vector part: 4 points along k ------------------------------------- */
.Lvec:
        vmovupd (%rax,%r10,8), %ymm0            /* c = src(i,j,k)   */
        vaddpd  %ymm0, %ymm0, %ymm7             /* 2 * c            */
        vmovupd (%rbx,%r10,8), %ymm1            /* src(i-1,j,k)     */
        vmovupd (%rbp,%r10,8), %ymm2            /* src(i+1,j,k)     */
        vsubpd  %ymm7, %ymm2, %ymm2             /* (i+1) - 2*c      */
        vmovupd (%r12,%r10,8), %ymm3            /* src(i,j-1,k)     */
        vmovupd (%r13,%r10,8), %ymm4            /* src(i,j+1,k)     */
        vaddpd  %ymm1, %ymm2, %ymm2             /* d_i              */
        vmulpd  %ymm15, %ymm2, %ymm2            /* 0.125 * d_i      */
        vaddpd  %ymm2, %ymm0, %ymm1             /* c + 0.125*d_i    */
        vsubpd  %ymm7, %ymm4, %ymm4             /* (j+1) - 2*c      */
        vaddpd  %ymm3, %ymm4, %ymm4             /* d_j              */
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd 8(%rax,%r10,8), %ymm5           /* src(i,j,k+1)     */
        vmovupd -8(%rax,%r10,8), %ymm6          /* src(i,j,k-1)     */
        vsubpd  %ymm7, %ymm5, %ymm5             /* (k+1) - 2*c      */
        vaddpd  %ymm6, %ymm5, %ymm5             /* d_k              */
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%r10,8)            /* dst(i,j,k)       */
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .Lvec

/* ---- scalar part: remaining points along k ----------------------------- */
.Lvec_done:
        leaq    -2(%rsi), %r11                  /* n - 2 */
        cmpq    %r11, %r10
        jg      .Lj_end

.Lsca:
        vmovsd  (%rax,%r10,8), %xmm0            /* c */
        vaddsd  %xmm0, %xmm0, %xmm7             /* 2 * c */
        vmovsd  (%rbx,%r10,8), %xmm1
        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm7, %xmm2, %xmm2
        vmovsd  (%r12,%r10,8), %xmm3
        vmovsd  (%r13,%r10,8), %xmm4
        vaddsd  %xmm1, %xmm2, %xmm2             /* d_i */
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm1
        vsubsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4             /* d_j */
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vmovsd  8(%rax,%r10,8), %xmm5
        vmovsd  -8(%rax,%r10,8), %xmm6
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5             /* d_k */
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%r10,8)
        addq    $1, %r10
        cmpq    %r11, %r10
        jle     .Lsca

/* ---- next j ----------------------------------------------------------- */
.Lj_end:
        leaq    (%rax,%rsi,8), %rax             /* -> &src(i,j+1,0) */
        leaq    (%r14,%rsi,8), %r14             /* -> &dst(i,j+1,0) */
        incq    %r9
        cmpq    %r11, %r9                       /* r11 = n-2        */
        jle     .Lj

/* ---- next i (rax/r14 sit at (i,n-1,0); +8n gives (i+1,0,0)) ----------- */
        leaq    (%rax,%rsi,8), %rax
        leaq    (%r14,%rsi,8), %r14
        incq    %r8
        cmpq    %r11, %r8
        jle     .Li

/* ---- half-step finished: swap source and destination ------------------ */
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalf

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
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
