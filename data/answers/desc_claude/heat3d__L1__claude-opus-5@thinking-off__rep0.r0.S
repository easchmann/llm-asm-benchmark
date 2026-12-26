/* heat3d: 3-D 7-point Jacobi stencil, AVX, x86-64 System V */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* ---------------------------------------------------------------
   void heat3d(long tsteps, long n, double *A, double *B)
     rdi = tsteps, rsi = n, rdx = A, rcx = B

   Per sweep register usage:
     r8  = src base            r9  = dst base
     r10 = plane bytes n*n*8   r11 = row bytes n*8
     rbx = i trip count        r12 = j trip count
     r13 = &src[i][j][0]       r14 = &dst[i][j][0]
     rax = k                   rcx = remaining k count
     rdx, r15 = scratch addresses
     ymm14 = 0.125             ymm15 = 2.0

   Evaluation order matches the C source exactly:
     t  = c
     t += 0.125*((src[i+1][j][k] - 2*c) + src[i-1][j][k])
     t += 0.125*((src[i][j+1][k] - 2*c) + src[i][j-1][k])
     t += 0.125*((src[i][j][k+1] - 2*c) + src[i][j][k-1])
   --------------------------------------------------------------- */

    .macro SWEEP
    movq    %rsi, %rbx
    subq    $2, %rbx                    /* n-2 planes            */
    leaq    (%r8,%r10), %r13            /* &src[1][0][0]         */
    leaq    (%r9,%r10), %r14            /* &dst[1][0][0]         */
    addq    %r11, %r13                  /* &src[1][1][0]         */
    addq    %r11, %r14                  /* &dst[1][1][0]         */

.Li_loop\@:
    movq    %rsi, %r12
    subq    $2, %r12                    /* n-2 rows              */

.Lj_loop\@:
    movq    $1, %rax                    /* k = 1                 */
    movq    %rsi, %rcx
    subq    $2, %rcx                    /* n-2 values of k       */
    cmpq    $4, %rcx
    jb      .Lk_tail\@

.Lk_vec\@:
    leaq    (%r13,%rax,8), %rdx         /* &src[i][j][k]         */
    vmovupd (%rdx), %ymm0               /* center                */
    vmulpd  %ymm15, %ymm0, %ymm1        /* 2*center              */

    /* ---- i direction ---- */
    vmovupd (%rdx,%r10,1), %ymm2        /* src[i+1][j][k]        */
    movq    %rdx, %r15
    subq    %r10, %r15
    vmovupd (%r15), %ymm3               /* src[i-1][j][k]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm4

    /* ---- j direction ---- */
    vmovupd (%rdx,%r11,1), %ymm2        /* src[i][j+1][k]        */
    movq    %rdx, %r15
    subq    %r11, %r15
    vmovupd (%r15), %ymm3               /* src[i][j-1][k]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    /* ---- k direction ---- */
    vmovupd 8(%rdx), %ymm2              /* src[i][j][k+1]        */
    vmovupd -8(%rdx), %ymm3             /* src[i][j][k-1]        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    vmovupd %ymm4, (%r14,%rax,8)

    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lk_vec\@

.Lk_tail\@:
    testq   %rcx, %rcx
    jz      .Lj_next\@

.Lk_tail_loop\@:
    leaq    (%r13,%rax,8), %rdx
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1

    vmovsd  (%rdx,%r10,1), %xmm2
    movq    %rdx, %r15
    subq    %r10, %r15
    vmovsd  (%r15), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm4

    vmovsd  (%rdx,%r11,1), %xmm2
    movq    %rdx, %r15
    subq    %r11, %r15
    vmovsd  (%r15), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  8(%rdx), %xmm2
    vmovsd  -8(%rdx), %xmm3
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    vmovsd  %xmm4, (%r14,%rax,8)

    incq    %rax
    decq    %rcx
    jnz     .Lk_tail_loop\@

.Lj_next\@:
    addq    %r11, %r13
    addq    %r11, %r14
    decq    %r12
    jnz     .Lj_loop\@

    /* skip the last row of this plane and the first row of the next */
    leaq    (%r13,%r11,2), %r13
    leaq    (%r14,%r11,2), %r14
    decq    %rbx
    jnz     .Li_loop\@
    .endm

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    movq    %rdi, -40(%rbp)             /* tsteps  */
    movq    %rdx, -48(%rbp)             /* A       */
    movq    %rcx, -56(%rbp)             /* B       */

    movq    %rsi, %r11
    shlq    $3, %r11                    /* n*8     */
    movq    %r11, %r10
    imulq   %rsi, %r10                  /* n*n*8   */
    movq    %r10, -64(%rbp)
    movq    %r11, -72(%rbp)

    vbroadcastsd .Lk125(%rip), %ymm14
    vbroadcastsd .Lk2(%rip), %ymm15

.Ltime_loop:
    /* ---- B <- stencil(A) ---- */
    movq    -48(%rbp), %r8
    movq    -56(%rbp), %r9
    movq    -64(%rbp), %r10
    movq    -72(%rbp), %r11
    SWEEP

    /* ---- A <- stencil(B) ---- */
    movq    -56(%rbp), %r8
    movq    -48(%rbp), %r9
    movq    -64(%rbp), %r10
    movq    -72(%rbp), %r11
    SWEEP

    decq    -40(%rbp)
    jnz     .Ltime_loop

.Lret:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.Lk125:
    .double 0.125
.Lk2:
    .double 2.0
