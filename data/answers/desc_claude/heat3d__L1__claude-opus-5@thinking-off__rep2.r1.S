/*  heat3d - 3-D 7-point Jacobi heat stencil
 *  x86-64 System V, GNU as (AT&T syntax), SSE2 / AVX / AVX2 only.
 */

        .section .rodata
        .align  8
.LC125: .double 0.125
.LC25:  .double 0.25

        .text
        .globl  heat3d
        .type   heat3d, @function

/* ================================================================
 *  void heat3d(long tsteps, long n, double *A, double *B)
 *      rdi = tsteps   rsi = n   rdx = A   rcx = B
 *
 *  element (i,j,k) lives at index ((i*n + j)*n + k)
 *
 *  dst(i,j,k) = 0.25*c + 0.125*(xm+xp+ym+yp+zm+zp)
 *     (algebraically identical to
 *      c + .125*(xp-2c+xm) + .125*(yp-2c+ym) + .125*(zp-2c+zm))
 *
 *  stack frame, %rbp relative.  IMPORTANT: the callee-saved
 *  registers are pushed BEFORE %rbp is established, so these
 *  slots are private scratch space and cannot overlap them.
 *      -8   remaining time steps
 *      -16  A
 *      -24  B
 *      -32  n-1         (exclusive bound of the i and j loops)
 *      -40  kvecbytes   = ((n-2) & ~3) * 8
 *      -48  kcntbytes   = (n-2) * 8
 *      -56  rowdelta    = jstride - kcntbytes
 *
 *  persistent registers
 *      r8    = i stride in bytes = n*n*8
 *      r9    = j stride in bytes = n*8
 *      ymm12 = {0.125 x4}      ymm13 = {0.25 x4}
 *      xmm14 = 0.125           xmm15 = 0.25
 *
 *  inside a sweep
 *      r10 = p = &src(i-1, j,   k)      (i-1 plane cursor)
 *      r11 = q = &src(i,   j-1, k)      (j-1 row cursor)
 *      rbx = d = &dst(i,   j,   k)
 *      r12 = i     r13 = j
 *      rdi = end of vectorised part     rsi = end of row
 *
 *  all seven operands are reachable from p and q with scaled
 *  addressing, so no extra address arithmetic is needed:
 *      center  (%r10,%r8,1)      k-1/k+1  -8/+8(%r10,%r8,1)
 *      i-1     (%r10)            i+1      (%r10,%r8,2)
 *      j-1     (%r11)            j+1      (%r11,%r9,2)
 * ================================================================ */

/* ---------------- one full pass: srcslot -> dstslot -------------- */
        .macro  SWEEP srcslot, dstslot, tag

        movq    $1, %r12                        /* i = 1 */
.Li\tag:
        movq    %r12, %rax
        imulq   %r8, %rax                       /* i * istride */

        movq    \srcslot, %rcx
        addq    %rax, %rcx                      /* &src(i,0,0)       */
        leaq    8(%rcx), %r11                   /* q = &src(i,0,1)   */
        subq    %r8, %rcx                       /* &src(i-1,0,0)     */
        addq    %r9, %rcx
        leaq    8(%rcx), %r10                   /* p = &src(i-1,1,1) */

        movq    \dstslot, %rcx
        addq    %rax, %rcx
        addq    %r9, %rcx
        leaq    8(%rcx), %rbx                   /* d = &dst(i,1,1)   */

        movq    $1, %r13                        /* j = 1 */
.Lj\tag:
        movq    %r10, %rdi
        addq    -40(%rbp), %rdi                 /* vector limit */
        movq    %r10, %rsi
        addq    -48(%rbp), %rsi                 /* row limit    */

        cmpq    %rdi, %r10
        jae     .Ltail\tag
        .p2align 4
.Lvec\tag:
        vmovupd (%r10,%r8,1), %ymm0             /* center  */
        vmovupd 8(%r10,%r8,1), %ymm1            /* k+1     */
        vaddpd  -8(%r10,%r8,1), %ymm1, %ymm1    /* + k-1   */
        vaddpd  (%r10), %ymm1, %ymm1            /* + i-1   */
        vaddpd  (%r10,%r8,2), %ymm1, %ymm1      /* + i+1   */
        vaddpd  (%r11), %ymm1, %ymm1            /* + j-1   */
        vaddpd  (%r11,%r9,2), %ymm1, %ymm1      /* + j+1   */
        vmulpd  %ymm13, %ymm0, %ymm0            /* 0.25*c  */
        vmulpd  %ymm12, %ymm1, %ymm1            /* .125*s  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %rbx
        cmpq    %rdi, %r10
        jb      .Lvec\tag

.Ltail\tag:
        cmpq    %rsi, %r10
        jae     .Lrowend\tag
.Lscal\tag:
        vmovsd  (%r10,%r8,1), %xmm0
        vmovsd  8(%r10,%r8,1), %xmm1
        vaddsd  -8(%r10,%r8,1), %xmm1, %xmm1
        vaddsd  (%r10), %xmm1, %xmm1
        vaddsd  (%r10,%r8,2), %xmm1, %xmm1
        vaddsd  (%r11), %xmm1, %xmm1
        vaddsd  (%r11,%r9,2), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx)
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rbx
        cmpq    %rsi, %r10
        jb      .Lscal\tag

.Lrowend\tag:
        movq    -56(%rbp), %rax                 /* jstride - kcntbytes */
        addq    %rax, %r10
        addq    %rax, %r11
        addq    %rax, %rbx
        incq    %r13
        cmpq    -32(%rbp), %r13
        jb      .Lj\tag

        incq    %r12
        cmpq    -32(%rbp), %r12
        jb      .Li\tag
        .endm

/* ------------------------------ body ---------------------------- */
heat3d:
        /* save callee-saved registers FIRST, then build the frame,
         * so the rbp-relative scratch slots never overlap them. */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $64, %rsp

        testq   %rdi, %rdi
        jle     .Lout
        cmpq    $3, %rsi
        jl      .Lout

        movq    %rdi, -8(%rbp)                  /* tsteps */
        movq    %rdx, -16(%rbp)                 /* A      */
        movq    %rcx, -24(%rbp)                 /* B      */

        movq    %rsi, %rax
        decq    %rax
        movq    %rax, -32(%rbp)                 /* n-1 */

        movq    %rsi, %r9
        shlq    $3, %r9                         /* jstride = n*8   */
        movq    %rsi, %r8
        imulq   %rsi, %r8
        shlq    $3, %r8                         /* istride = n*n*8 */

        movq    %rsi, %rax
        subq    $2, %rax                        /* n-2 */
        movq    %rax, %rcx
        shlq    $3, %rcx
        movq    %rcx, -48(%rbp)                 /* kcntbytes */
        movq    %r9, %rdx
        subq    %rcx, %rdx
        movq    %rdx, -56(%rbp)                 /* rowdelta  */
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rax, -40(%rbp)                 /* kvecbytes */

        vbroadcastsd    .LC125(%rip), %ymm12
        vbroadcastsd    .LC25(%rip), %ymm13
        vmovsd  .LC125(%rip), %xmm14
        vmovsd  .LC25(%rip), %xmm15

.Ltime:
        SWEEP   -16(%rbp), -24(%rbp), _ab       /* A -> B */
        SWEEP   -24(%rbp), -16(%rbp), _ba       /* B -> A */
        decq    -8(%rbp)
        jnz     .Ltime

.Lout:
        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
