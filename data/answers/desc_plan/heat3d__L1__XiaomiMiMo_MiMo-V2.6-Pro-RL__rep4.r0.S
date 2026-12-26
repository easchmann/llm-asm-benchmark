/*  heat3d.S
 *
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler / AT&T syntax.
 *  Uses AVX (256-bit packed double) for the bulk of the inner loops and
 *  AVX scalar double instructions for the remaining 0..3 elements of every
 *  row.  No AVX-512, no FMA, no function calls.
 *
 *  Memory layout:  element (i,j,k) is at offset 8*((i*n + j)*n + k), i.e.
 *      byte stride for k:  sj/...  8        (contiguous)
 *      byte stride for j:  si/...  8*n
 *      byte stride for i:            8*n*n
 */

        .file   "heat3d.S"

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        /* ---------- prologue ---------------------------------------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep %rsp 16-byte aligned    */

        /* ---------- constants derived from the arguments ------------ */
        movq    %rsi, %r12
        subq    $2, %r12                /* r12 = nint = n-2             */

        leaq    (,%rsi,8), %r13         /* r13 = sj = 8*n               */
        movq    %r13, %r15
        negq    %r15                    /* r15 = -sj                    */

        movq    %rsi, %r14
        imulq   %rsi, %r14              /* r14 = n*n                    */
        leaq    (,%r14,8), %r14         /* r14 = si = 8*n*n             */
        movq    %r14, %rbp
        negq    %rbp                    /* rbp = -si                    */

        movq    %r12, %r10
        shrq    $2, %r10                /* r10 = nvec  = (n-2)/4        */
        movq    %r12, %r11
        andq    $3, %r11                /* r11 = ntail = (n-2)%4        */

        leaq    (%rdi,%rdi), %rbx       /* rbx = 2*tsteps sweeps        */
        movq    %rdx, %r8               /* r8  = src base U (= A)       */
        movq    %rcx, %r9
        subq    %rdx, %r9               /* r9  = delta = dest - src     */

        vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in every lane          */

        /* -------------------------------------------------------------
         * One "sweep" performs   dst(i,j,k) = stencil(src)   for all
         * interior points.  The sweeps run with the role of src/dst
         * exchanged every time:  B<-st(A), A<-st(B), B<-st(A), ...
         * ----------------------------------------------------------- */
        .p2align 4
.L_sweep:
        /* R = U + si + sj + 8  ->  address of source element (1,1,1)   */
        leaq    (%r8,%r14,1), %rax
        leaq    8(%rax,%r13,1), %rax

        movq    %r12, %rdi              /* i counter: nint times        */
        .p2align 4
.Li_loop:
        movq    %r12, %rsi              /* j counter: nint times        */
.Lj_loop:
        movq    %rax, %rdx              /* C = address of src(i,j,1)    */

        /* ----- vector loop: groups of 4 consecutive k values -------- */
        movq    %r10, %rcx
        testq   %rcx, %rcx
        jz      .L_vec_done
        .p2align 4
.L_vec:
        vmovupd (%rdx), %ymm0                   /* c = src(i,j,k..k+3)  */
        vaddpd  %ymm0, %ymm0, %ymm2             /* 2c                   */

        vmovupd (%rdx,%r14,1), %ymm3            /*  src(i+1,j,k)        */
        vmovupd (%rdx,%rbp,1), %ymm4            /*  src(i-1,j,k)        */
        vaddpd  %ymm4, %ymm3, %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3             /* ip+im-2c             */
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0             /* c + 0.125*di         */

        vmovupd (%rdx,%r13,1), %ymm3            /*  src(i,j+1,k)        */
        vmovupd (%rdx,%r15,1), %ymm4            /*  src(i,j-1,k)        */
        vaddpd  %ymm4, %ymm3, %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0             /* + 0.125*dj           */

        vmovupd 8(%rdx), %ymm3                 /*  src(i,j,k+1)        */
        vmovupd -8(%rdx), %ymm4                /*  src(i,j,k-1)        */
        vaddpd  %ymm4, %ymm3, %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0             /* + 0.125*dk           */

        vmovupd %ymm0, (%rdx,%r9,1)             /* dst(i,j,k..k+3)      */
        addq    $32, %rdx
        decq    %rcx
        jnz     .L_vec
.L_vec_done:

        /* ----- scalar tail: 0..3 remaining k values ---------------- */
        movq    %r11, %rcx
        testq   %rcx, %rcx
        jz      .L_tail_done
.L_tail:
        vmovsd  (%rdx), %xmm0                   /* c                    */
        vaddsd  %xmm0, %xmm0, %xmm2             /* 2c                   */

        vmovsd  (%rdx,%r14,1), %xmm3
        vmovsd  (%rdx,%rbp,1), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        vmovsd  (%rdx,%r13,1), %xmm3
        vmovsd  (%rdx,%r15,1), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        vmovsd  8(%rdx), %xmm3
        vmovsd  -8(%rdx), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        vmovsd  %xmm0, (%rdx,%r9,1)             /* dst(i,j,k)           */
        addq    $8, %rdx
        decq    %rcx
        jnz     .L_tail
.L_tail_done:

        addq    %r13, %rax                      /* next row: R += sj    */
        decq    %rsi
        jnz     .Lj_loop

        /* next i-plane:  after the row steps R = (i,n-1,1), the move to
         * (i+1,1,1) needs exactly 2*sj ( = si - (n-2)*sj ).            */
        addq    %r13, %rax
        addq    %r13, %rax
        decq    %rdi
        jnz     .Li_loop

        /* ---------- end of one sweep: exchange src and dst ---------- */
        addq    %r9, %r8                /* U  now points at former dest */
        negq    %r9                     /* delta is negated             */
        decq    %rbx
        jnz     .L_sweep

        /* ---------- epilogue --------------------------------------- */
        vzeroupper
        addq    $8, %rsp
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
