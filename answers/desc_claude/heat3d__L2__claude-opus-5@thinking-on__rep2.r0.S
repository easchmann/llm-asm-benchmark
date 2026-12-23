/* heat3d: 3-D explicit heat-equation stencil (PolyBench "heat-3d" kernel)
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (1 <= i,j,k <= n-2)
 *           B[i][j][k] = A[i][j][k] + 0.125*( (A[i+1][j][k]-2A+A[i-1][j][k])
 *                                          + (A[i][j+1][k]-2A+A[i][j-1][k])
 *                                          + (A[i][j][k+1]-2A+A[i][j][k-1]) );
 *       for (1 <= i,j,k <= n-2)
 *           A[i][j][k] = B[i][j][k] + 0.125*( ... same from B ... );
 *   }
 *
 * Multiplying by the power of two 0.125 is exact, so folding the three
 * separate "0.125*(...)" factors into a single multiply of the summed
 * differences is bit-identical to the scalar reference.
 *
 * System V AMD64:  rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Register usage inside the sweeps:
 *   rax : remaining k count          rsi : src cursor (i,j,k)
 *   rdi : dst cursor                 rbx :  +n*8   (j stride)
 *   rbp : -n*8                       r12 :  +n*n*8 (i stride)
 *   r13 : -n*n*8                     r8  : src row base (i,j,1)
 *   r9  : dst row base               r10 : i counter
 *   r11 : j counter                  r14/r15 : A / B
 *   0(%rsp)  = remaining tsteps
 *   8(%rsp)  = n-2
 *   16(%rsp) = i-advance = n*n*8 - (n-2)*n*8
 *   ymm15 = broadcast 0.125
 */

        .section .rodata
        .align  8
.LC_eighth:
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function

/* ------------------------------------------------------------------ */
/* one full sweep:  dst <- stencil(src)                                */
/* ------------------------------------------------------------------ */
        .macro  STEP s, d
        /* row base pointers for (i=1, j=1, k=1) */
        movq    \s, %r8
        addq    %r12, %r8
        addq    %rbx, %r8
        addq    $8, %r8
        movq    \d, %r9
        addq    %r12, %r9
        addq    %rbx, %r9
        addq    $8, %r9
        movq    8(%rsp), %r10           /* i count = n-2 */
.Li\@:
        movq    8(%rsp), %r11           /* j count = n-2 */
.Lj\@:
        movq    %r8, %rsi
        movq    %r9, %rdi
        movq    8(%rsp), %rax           /* k count = n-2 */
        subq    $4, %rax
        jb      .Lt\@

        /* ---- 4 doubles at a time ---- */
        .align  16
.Lv\@:
        vmovupd (%rsi), %ymm0                   /* c                     */
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c                   */
        vmovupd (%rsi,%r12), %ymm2              /* A[i+1]                */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rsi,%r13), %ymm2, %ymm2       /* Di                    */
        vmovupd (%rsi,%rbx), %ymm3              /* A[j+1]                */
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rsi,%rbp), %ymm3, %ymm3       /* Dj                    */
        vmovupd 8(%rsi), %ymm4                  /* A[k+1]                */
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%rsi), %ymm4, %ymm4          /* Dk                    */
        vaddpd  %ymm3, %ymm2, %ymm2             /* Di+Dj                 */
        vaddpd  %ymm4, %ymm2, %ymm2             /* +Dk                   */
        vmulpd  %ymm15, %ymm2, %ymm2            /* *0.125                */
        vaddpd  %ymm0, %ymm2, %ymm2             /* + c                   */
        vmovupd %ymm2, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
        jae     .Lv\@
.Lt\@:
        addq    $4, %rax
        jz      .Lk\@

        /* ---- scalar remainder ---- */
.Ls\@:
        vmovsd  (%rsi), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rsi,%r12), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rsi,%r13), %xmm2, %xmm2
        vmovsd  (%rsi,%rbx), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rsi,%rbp), %xmm3, %xmm3
        vmovsd  8(%rsi), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%rsi), %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Ls\@
.Lk\@:
        addq    %rbx, %r8               /* next j row */
        addq    %rbx, %r9
        decq    %r11
        jnz     .Lj\@
        addq    16(%rsp), %r8           /* next i plane */
        addq    16(%rsp), %r9
        decq    %r10
        jnz     .Li\@
        .endm

/* ------------------------------------------------------------------ */
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        movq    %rdx, %r14              /* A */
        movq    %rcx, %r15              /* B */
        movq    %rdi, (%rsp)            /* tsteps */

        leaq    0(,%rsi,8), %rbx        /* j stride =  8n   */
        movq    %rbx, %r12
        imulq   %rsi, %r12              /* i stride =  8n*n */
        movq    %rbx, %rbp
        negq    %rbp                    /* -8n   */
        movq    %r12, %r13
        negq    %r13                    /* -8n*n */

        leaq    -2(%rsi), %rax          /* n-2 */
        movq    %rax, 8(%rsp)
        imulq   %rbx, %rax              /* (n-2)*8n */
        movq    %r12, %rdx
        subq    %rax, %rdx
        movq    %rdx, 16(%rsp)          /* i-advance */

        vbroadcastsd .LC_eighth(%rip), %ymm15

.Ltloop:
        STEP    %r14, %r15              /* B <- stencil(A) */
        STEP    %r15, %r14              /* A <- stencil(B) */
        decq    (%rsp)
        jnz     .Ltloop

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
