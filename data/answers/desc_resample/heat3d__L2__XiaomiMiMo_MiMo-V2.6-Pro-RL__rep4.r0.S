/*
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  Interior 3-D heat stencil on n x n x n arrays (last index fastest):
 *
 *     B(i,j,k) = A(i,j,k) + 0.125*[ (A(i+1,j,k)-2A(i,j,k)+A(i-1,j,k))
 *                                  +(A(i,j+1,k)-2A(i,j,k)+A(i,j-1,k))
 *                                  +(A(i,j,k+1)-2A(i,j,k)+A(i,j,k-1)) ]
 *              = 0.125*[ sum of the six neighbours + 2*A(i,j,k) ]
 *
 *  then the symmetric update B -> A; boundary elements are never written.
 *
 *  Register use (System V):
 *      %rdi = tsteps -> %rsi (counter)
 *      %rdx = A, %rcx = B
 *      %r12 = +8n          (stride of one j line)      %r13 = -8n
 *      %r14 = +8n^2        (stride of one i plane)     %r15 = -8n^2
 *      %r10 = n-2, %r9 = destination-source byte offset
 *      %rax = i counter, %r8 = j counter
 *      %rbx = address of src(i,j,1), %rbp = k pointer, %r11 = scratch
 *      %ymm15 = 0.125 (broadcast), %xmm14 = 0.125 (scalar)
 */

        .text

/* ------------------------------------------------------------------ *
 *  vector chunk: 4 interior k values, source base register \b
 * ------------------------------------------------------------------ */
.macro CHUNK b
        vmovupd   0(\b),    %ymm0            /* centre                    */
        vaddpd    %ymm0, %ymm0, %ymm0        /* 2c                        */
        vmovupd  -8(\b),    %ymm1            /* k-1                       */
        vaddpd    8(\b), %ymm1, %ymm1        /* + k+1                     */
        vmovupd   0(\b,%r13), %ymm2          /* j-1                       */
        vaddpd    0(\b,%r12), %ymm2, %ymm2   /* + j+1                     */
        vmovupd   0(\b,%r15), %ymm3          /* i-1                       */
        vaddpd    0(\b,%r14), %ymm3, %ymm3   /* + i+1                     */
        vaddpd    %ymm2, %ymm1, %ymm1        /* (k neighbours)+(j neigh.) */
        vaddpd    %ymm0, %ymm3, %ymm3        /* (i neighbours)+2c         */
        vaddpd    %ymm3, %ymm1, %ymm1        /* total                     */
        vmulpd    %ymm15, %ymm1, %ymm1       /* * 0.125                   */
        vmovupd   %ymm1, 0(\b,%r9)           /* store into destination    */
.endm

/* ------------------------------------------------------------------ *
 *  scalar chunk: 1 interior k value  (used only when n < 6)
 * ------------------------------------------------------------------ */
.macro SCHUNK b
        vmovsd    0(\b),    %xmm0
        vaddsd    %xmm0, %xmm0, %xmm0
        vmovsd   -8(\b),    %xmm1
        vaddsd    8(\b), %xmm1, %xmm1
        vmovsd    0(\b,%r13), %xmm2
        vaddsd    0(\b,%r12), %xmm2, %xmm2
        vmovsd    0(\b,%r15), %xmm3
        vaddsd    0(\b,%r14), %xmm3, %xmm3
        vaddsd    %xmm2, %xmm1, %xmm1
        vaddsd    %xmm0, %xmm3, %xmm3
        vaddsd    %xmm3, %xmm1, %xmm1
        vmulsd    %xmm14, %xmm1, %xmm1
        vmovsd    %xmm1, 0(\b,%r9)
.endm

/* ------------------------------------------------------------------ *
 *  one sweep: dst(i,j,k) <- f(src(i,j,k)) for 1 <= i,j,k <= n-2
 *  \abase = source base address register, %r9 = dst - src
 * ------------------------------------------------------------------ */
.macro SWEEP abase
        leaq      8(\abase,%r14), %rbx       /* &src(1,1,1)               */
        addq      %r12, %rbx
        movq      %r10, %rax                 /* i counter = n-2           */
.Li\@:
        movq      %r10, %r8                  /* j counter = n-2           */
.Lj\@:
        cmpq      $4, %r10                   /* nk = n-2 < 4 -> scalar    */
        jb        .Lsc\@
        leaq      -32(%rbx,%r10,8), %r11     /* start of the last chunk   */
        movq      %rbx, %rbp                 /* k pointer                 */
        cmpq      %r11, %rbp
        jae       .Lfin\@                    /* nk == 4 : no regular step */
.Lkv\@:
        CHUNK     %rbp
        addq      $32, %rbp
        cmpq      %r11, %rbp
        jb        .Lkv\@
.Lfin\@:
        CHUNK     %r11                       /* final chunk k=nk-3..nk    */
        jmp       .Lnx\@
.Lsc\@:
        movq      %r10, %r11
        movq      %rbx, %rbp
.Lsl\@:
        SCHUNK    %rbp
        addq      $8, %rbp
        decq      %r11
        jnz       .Lsl\@
.Lnx\@:
        addq      %r12, %rbx                 /* next j line               */
        decq      %r8
        jnz       .Lj\@
        addq      %r12, %rbx                 /* j walked by (n-2)*8n;     */
        addq      %r12, %rbx                 /* 2*8n brings us to (i+1,1) */
        decq      %rax
        jnz       .Li\@
.endm

/* ------------------------------------------------------------------ */

        .p2align  5
        .globl    heat3d
        .type     heat3d, @function
heat3d:
        pushq     %rbx
        pushq     %rbp
        pushq     %r12
        pushq     %r13
        pushq     %r14
        pushq     %r15

        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */

        movq      %rsi, %rax
        shlq      $3, %rax                   /* 8n                        */
        movq      %rax, %r12                 /* +8n                       */
        negq      %rax
        movq      %rax, %r13                 /* -8n                       */
        imulq     %rsi, %rax                 /* -8n^2                     */
        movq      %rax, %r15                 /* -8n^2                     */
        negq      %rax
        movq      %rax, %r14                 /* +8n^2                     */

        leaq      -2(%rsi), %r10             /* n-2                       */
        movq      %rdi, %rsi                 /* tsteps counter            */

        movq      %rcx, %r9
        subq      %rdx, %r9                  /* %r9 = B - A               */

        vbroadcastsd .Lc0125(%rip), %ymm15
        vmovsd    .Lc0125(%rip), %xmm14

        .p2align  4
.Ltloop:
        SWEEP     %rdx                       /* B <- f(A)                 */
        negq      %r9
        SWEEP     %rcx                       /* A <- f(B)                 */
        negq      %r9
        decq      %rsi
        jnz       .Ltloop

        vzeroupper
        popq      %r15
        popq      %r14
        popq      %r13
        popq      %r12
        popq      %rbp
        popq      %rbx
        ret
        .size     heat3d, .-heat3d

        .section  .rodata
        .align    8
.Lc0125:
        .double   0.125
