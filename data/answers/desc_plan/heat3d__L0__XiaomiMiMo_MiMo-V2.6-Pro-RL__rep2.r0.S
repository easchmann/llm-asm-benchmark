/* heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 * Uses AVX (256-bit packed doubles) for the bulk of the work and
 * VEX-encoded scalar doubles for the remainder elements.
 * No AVX-512, no FMA, no function calls.
 *
 * -- algorithm --------------------------------------------------------
 *
 * One timestep = two "half sweeps", each of which reads only from one
 * array and writes only interior elements of the other array:
 *
 *      B[i,j,k] = 0.125*(A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
 *               + 0.125*(A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
 *               + 0.125*(A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
 *               + A[i,j,k]                (1 <= i,j,k <= n-2)
 *
 * followed by the same formula with A and B swapped.  Because source and
 * destination never overlap, the traversal order is free and exactly the
 * C operation order (left to right, no FMA, no x87) is preserved, so the
 * results are bit-identical to the reference C code.
 *
 * -- registers (persistent) ------------------------------------------
 *
 *      r12  remaining timesteps
 *      rsi  n                     (clobbered during setup: kept only as
 *                                  scratch afterwards)
 *      rbx  N2 = n-2              trip count of all three inner loops
 *      rbp  Dj = +8*n             byte stride of one j step
 *      r10  -Dj
 *      r13  Di = +8*n*n           byte stride of one i step
 *      r11  -Di
 *      r14  source base           (A at the start of a half sweep)
 *      r15  destination base      (B at the start of a half sweep)
 *      ymm10  [0.125 0.125 0.125 0.125]
 *
 * -- registers (inside a half sweep) ---------------------------------
 *
 *      r9   delta = dst - src     (store address = r8 + r9)
 *      rax  &(i, j, 0) of the source
 *      r8   &(i, j, k) of the source, k starts at 1
 *      rdi  vector / scalar loop counter
 *      rcx  rows left in the current plane
 *      rdx  planes left
 *
 * Neighbour addressing from r8:
 *      k+1 :  8(r8)    k-1 : -8(r8)
 *      j+1 : (r8,rbp)  j-1 : (r8,r10)
 *      i+1 : (r8,r13)  i-1 : (r8,r11)
 */

        .text

/* ---------------------------------------------------------------
 * half_sweep macro: src = r14, dst = r15, interior only, one full
 * sweep of the 3D stencil.  Expanded twice per timestep.
 * --------------------------------------------------------------- */

        .macro half_sweep

        movq    %r15, %r9
        subq    %r14, %r9                       /* delta = dst - src      */

        movq    %rbx, %rdx                      /* i counter = N2         */
        leaq    (%r14, %r13), %rax              /* src + Di               */
        addq    %rbp, %rax                      /* rax = &(1, 1, 0)       */

.Lp\@:                                          /* ---- i loop (planes)   */
        movq    %rbx, %rcx                      /* j counter = N2         */

.Lj\@:                                          /* ---- j loop (rows)     */
        leaq    8(%rax), %r8                    /* r8 = &(i, j, 1)        */

        /* ---------- vector part : 4 doubles (256 bit) --------- */
        movq    %rbx, %rdi
        shrq    $2, %rdi                        /* q = (n-2)/4            */
        testq   %rdi, %rdi
        jz      .Lvend\@

.Lv\@:
        vmovupd (%r8), %ymm0                    /* c = A[i,j,k]           */
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c  (exact)           */

        vmovupd (%r8, %r13), %ymm2              /* A[i+1,j,k]             */
        vsubpd  %ymm1, %ymm2, %ymm3             /* A[i+1] - 2c            */
        vmovupd (%r8, %r11), %ymm2              /* A[i-1,j,k]             */
        vaddpd  %ymm2, %ymm3, %ymm3             /* t1                     */
        vmulpd  %ymm10, %ymm3, %ymm3            /* s1 = 0.125*t1          */

        vmovupd (%r8, %rbp), %ymm2              /* A[i,j+1,k]             */
        vsubpd  %ymm1, %ymm2, %ymm4
        vmovupd (%r8, %r10), %ymm2              /* A[i,j-1,k]             */
        vaddpd  %ymm2, %ymm4, %ymm4             /* t2                     */
        vmulpd  %ymm10, %ymm4, %ymm4            /* s2 = 0.125*t2          */

        vmovupd 8(%r8), %ymm2                   /* A[i,j,k+1]             */
        vsubpd  %ymm1, %ymm2, %ymm5
        vmovupd -8(%r8), %ymm2                  /* A[i,j,k-1]             */
        vaddpd  %ymm2, %ymm5, %ymm5             /* t3                     */
        vmulpd  %ymm10, %ymm5, %ymm5            /* s3 = 0.125*t3          */

        vaddpd  %ymm4, %ymm3, %ymm6             /* (s1 + s2)              */
        vaddpd  %ymm5, %ymm6, %ymm6             /* + s3                   */
        vaddpd  %ymm0, %ymm6, %ymm6             /* + c                    */
        vmovupd %ymm6, (%r8, %r9)               /* store to dst           */

        addq    $32, %r8
        decq    %rdi
        jnz     .Lv\@
.Lvend\@:

        /* ---------- scalar tail : (n-2) mod 4 elements --------- */
        movq    %rbx, %rdi
        andq    $3, %rdi
        jz      .Ltend\@

.Lt\@:
        vmovsd  (%r8), %xmm0                    /* c                      */
        vaddsd  %xmm0, %xmm0, %xmm1             /* 2*c                    */

        vmovsd  (%r8, %r13), %xmm2              /* A[i+1,j,k]             */
        vsubsd  %xmm1, %xmm2, %xmm3
        vmovsd  (%r8, %r11), %xmm2              /* A[i-1,j,k]             */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm10, %xmm3, %xmm3            /* s1                     */

        vmovsd  (%r8, %rbp), %xmm2              /* A[i,j+1,k]             */
        vsubsd  %xmm1, %xmm2, %xmm4
        vmovsd  (%r8, %r10), %xmm2              /* A[i,j-1,k]             */
        vaddsd  %xmm2, %xmm4, %xmm4
        vmulsd  %xmm10, %xmm4, %xmm4            /* s2                     */

        vmovsd  8(%r8), %xmm2                   /* A[i,j,k+1]             */
        vsubsd  %xmm1, %xmm2, %xmm5
        vmovsd  -8(%r8), %xmm2                  /* A[i,j,k-1]             */
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm10, %xmm5, %xmm5            /* s3                     */

        vaddsd  %xmm4, %xmm3, %xmm6             /* (s1 + s2)              */
        vaddsd  %xmm5, %xmm6, %xmm6             /* + s3                   */
        vaddsd  %xmm0, %xmm6, %xmm6             /* + c                    */
        vmovsd  %xmm6, (%r8, %r9)

        addq    $8, %r8
        decq    %rdi
        jnz     .Lt\@
.Ltend\@:

        /* next row */
        addq    %rbp, %rax                      /* -> (i, j+1, 0)         */
        decq    %rcx
        jnz     .Lj\@

        /* next plane : rax = (i, n-1, 0); +2*Dj = (i+1, 1, 0) since
           Di = n*Dj  ->  Di + Dj - (n-1)*Dj = 2*Dj                     */
        leaq    (%rax, %rbp, 2), %rax
        decq    %rdx
        jnz     .Lp\@

        .endm

/* ---------------------------------------------------------------
 * heat3d
 * --------------------------------------------------------------- */

        .p2align 4
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* guards: n >= 3 and tsteps >= 1 (given, but cheap to check) */
        cmpq    $3, %rsi
        jl      .Ldone
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r12                      /* tsteps                 */
        movq    %rsi, %rbx
        subq    $2, %rbx                        /* N2 = n-2               */

        leaq    (,%rsi,8), %rbp                 /* Dj = 8*n               */
        imulq   %rbp, %rsi                      /* rsi = n*Dj = Di        */
        movq    %rsi, %r13                      /* Di = 8*n*n             */
        movq    %rsi, %r11
        negq    %r11                            /* -Di                    */
        movq    %rbp, %r10
        negq    %r10                            /* -Dj                    */

        movq    %rdx, %r14                      /* src = A                */
        movq    %rcx, %r15                      /* dst = B                */

        vmovupd .Lc125(%rip), %ymm10            /* [0.125 x 4]            */

.Ltstep:
        half_sweep                              /* A -> B                 */
        xchgq   %r14, %r15
        half_sweep                              /* B -> A                 */
        xchgq   %r14, %r15                      /* src = A, dst = B again */

        decq    %r12
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d

        .section .rodata
        .balign 32
.Lc125:
        .quad   0x3FC0000000000000, 0x3FC0000000000000
        .quad   0x3FC0000000000000, 0x3FC0000000000000

        .section .note.GNU-stack,"",@progbits
