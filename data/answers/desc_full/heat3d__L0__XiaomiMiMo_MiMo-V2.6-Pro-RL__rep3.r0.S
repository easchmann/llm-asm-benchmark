/\
   void heat3d(long tsteps, long n, double *A, double *B)

   System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
   GNU as, AT&T syntax, x86-64 Linux.  SSE2/AVX/AVX2 only (no AVX-512),
   no calls to any other function.

   Element (i,j,k) of an n x n x n array is at index ((i)*n + (j))*n + (k),
   i.e. at byte offset   i*(n*n*8) + j*(n*8) + k*8 .

   The camera is kept simple and safe: the innermost loop runs over k (the
   contiguous dimension) and uses 4-wide AVX2 vectors with a small scalar
   tail (0..3 elements per row).  The arithmetic is performed in the same
   order as the C code:

        0.125*(a(i+1) - 2*a(ij) + a(i-1)) +
        0.125*(a(j+1) - 2*a(ij) + a(j-1)) +
        0.125*(a(k+1) - 2*a(ij) + a(k-1)) + a(ij)

   evaluated as  c + 0.125*((u1+u2)+u3),  with
   u1 = ((a(i+1)-2c) + a(i-1)), u2 = ((a(j+1)-2c) + a(j-1)),
   u3 = ((a(k+1)-2c) + a(k-1));  scaling by the power of two 0.125 is exact,
   so the rounded result is identical to the plain C evaluation order.
*/

    /* -----------------------------------------------------------------
       SWEEP sreg,dreg :

       Writes dst(i,j,k) = stencil(src) for 1 <= i,j,k <= n-2.

       \sreg / \dreg are registers holding the source / destination array
       bases.  Expects:
            rsi  = n
            r8   = n*8            (row stride, bytes)
            r9   = n*n*8          (plane stride, bytes)
            r10  = -r9
            r11  = -r8
            ymm15 = [0.125 0.125 0.125 0.125]
            xmm14 = 0.125
       Modifies only rax, rbx, rbp, r12, r13, r14, r15, ymm0-7, xmm0-7.
    ----------------------------------------------------------------- */
    .macro  SWEEP sreg, dreg
    movq    \sreg, %r12              /* src plane 0          */
    movq    \dreg, %r13              /* dst plane 0          */
    addq    %r9, %r12                /* -> plane i = 1       */
    addq    %r9, %r13
    leaq    -2(%rsi), %r14           /* i : n-2 iterations   */

1:  /* ---------------- plane loop ---------------- */
    leaq    8(%r12,%r8), %rax        /* src(i,1,1)           */
    leaq    8(%r13,%r8), %rbx        /* dst(i,1,1)           */
    leaq    -2(%rsi), %r15           /* j : n-2 iterations   */

2:  /* ---------------- row loop ---------------- */
    leaq    -2(%rsi), %rbp
    shrq    $2, %rbp                 /* (n-2)/4 vector chunks */
    testq   %rbp, %rbp
    jz      6f

3:  /* ---------------- vector loop (4 k's) ---------------- */
    /* loads: center, k+/-1, i+/-1, j+/-1 */
    vmovupd (%rax),          %ymm0   /* c  = src(i,j,k)              */
    vmovupd 8(%rax),         %ymm5   /* src(i,j,k+1)                 */
    vmovupd -8(%rax),        %ymm6   /* src(i,j,k-1)                 */
    vmovupd (%rax,%r9),      %ymm1   /* src(i+1,j,k)                 */
    vmovupd (%rax,%r10),     %ymm2   /* src(i-1,j,k)                 */
    vmovupd (%rax,%r8),      %ymm3   /* src(i,j+1,k)                 */
    vmovupd (%rax,%r11),     %ymm4   /* src(i,j-1,k)                 */

    vaddpd  %ymm0, %ymm0, %ymm7      /* 2 * c                        */
    vsubpd  %ymm7, %ymm1, %ymm1      /* u1 = (i+1) - 2c              */
    vaddpd  %ymm2, %ymm1, %ymm1      /* u1 = u1 + (i-1)              */
    vsubpd  %ymm7, %ymm3, %ymm3      /* u2 = (j+1) - 2c              */
    vaddpd  %ymm4, %ymm3, %ymm3      /* u2 = u2 + (j-1)              */
    vsubpd  %ymm7, %ymm5, %ymm5      /* u3 = (k+1) - 2c              */
    vaddpd  %ymm6, %ymm5, %ymm5      /* u3 = u3 + (k-1)              */

    vaddpd  %ymm3, %ymm1, %ymm1      /* u1 + u2                      */
    vaddpd  %ymm5, %ymm1, %ymm1      /* + u3                         */
    vmulpd  %ymm15,%ymm1, %ymm1      /* * 0.125                      */
    vaddpd  %ymm1, %ymm0, %ymm0      /* + center                     */
    vmovupd %ymm0, (%rbx)            /* store dst(i,j,k..k+3)        */

    addq    $32, %rax
    addq    $32, %rbx
    decq    %rbp
    jnz     3b

6:  /* ---------------- scalar tail, 0..3 k's ---------------- */
    leaq    -2(%rsi), %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      5f

4:  /* ---------------- tail loop (1 k) ---------------- */
    vmovsd  (%rax),          %xmm0   /* c                            */
    vmovsd  8(%rax),         %xmm5   /* k+1                          */
    vmovsd  -8(%rax),        %xmm6   /* k-1                          */
    vmovsd  (%rax,%r9),      %xmm1   /* i+1                          */
    vmovsd  (%rax,%r10),     %xmm2   /* i-1                          */
    vmovsd  (%rax,%r8),      %xmm3   /* j+1                          */
    vmovsd  (%rax,%r11),     %xmm4   /* j-1                          */

    vaddsd  %xmm0, %xmm0, %xmm7      /* 2 * c                        */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1      /* u1                           */
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3      /* u2                           */
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5      /* u3                           */
    vaddsd  %xmm3, %xmm1, %xmm1      /* u1 + u2                      */
    vaddsd  %xmm5, %xmm1, %xmm1      /* + u3                         */
    vmulsd  %xmm14,%xmm1, %xmm1      /* * 0.125                      */
    vaddsd  %xmm1, %xmm0, %xmm0      /* + center                     */
    vmovsd  %xmm0, (%rbx)            /* store dst(i,j,k)             */

    addq    $8, %rax
    addq    $8, %rbx
    decq    %rbp
    jnz     4b

5:  /* ---------------- next row ---------------- */
    addq    %r8, %rax
    addq    %r8, %rbx
    decq    %r15
    jnz     2b

    addq    %r9, %r12                /* next plane (i+1)             */
    addq    %r9, %r13
    decq    %r14
    jnz     1b
    .endm

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d,@function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps (outer loop counter), rsi = n, rdx = A, rcx = B  */
    leaq    (,%rsi,8), %r8           /* r8  = n*8     : row stride   */
    imulq   %rsi, %r8, %r9           /* r9  = n*n*8   : plane stride */
    movq    %r9, %r10
    negq    %r10                     /* r10 = -plane stride          */
    movq    %r8, %r11
    negq    %r11                     /* r11 = -row stride            */

    vmovupd .LC0(%rip), %ymm15       /* [0.125 0.125 0.125 0.125]    */
    vmovsd  .LC1(%rip), %xmm14       /* 0.125                        */

    .p2align 4
.Ltloop:
    SWEEP   %rdx, %rcx               /* A -> B                       */
    SWEEP   %rcx, %rdx               /* B -> A                       */
    decq    %rdi
    jnz     .Ltloop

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
    .double 0.125, 0.125, 0.125, 0.125
    .align  8
.LC1:
    .double 0.125
