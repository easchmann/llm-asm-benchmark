/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Memory layout:  element (i,j,k) is at index ((i*n)+j)*n+k, i.e. k is the
 * fastest varying (contiguous) dimension, j moves by n doubles, i by n*n.
 *
 * For every interior point (1 <= i,j,k <= n-2):
 *
 *   X[i][j][k] = Y[i][j][k]
 *                + 0.125*(Y[i][j][k+1] - 2*Y[i][j][k] + Y[i][j][k-1])
 *                + 0.125*(Y[i][j+1][k] - 2*Y[i][j][k] + Y[i][j-1][k])
 *                + 0.125*(Y[i+1][j][k] - 2*Y[i][j][k] + Y[i-1][j][k])
 *
 * A time step is:  B <- f(A), then A <- f(B).  Both sweeps are the same
 * kernel, so they are merged into a single loop of 2*tsteps sweeps with the
 * source/destination base pointers exchanged after every sweep (after an
 * even number of sweeps A holds the last written values, exactly as in the
 * original formulation).  The boundary planes of both arrays are never
 * touched.
 *
 * The innermost loop is vectorized over k (4 doubles with AVX); the j and i
 * loops advance pointers only:
 *      +8*n / -8*n          : j-neighbours
 *      +8*n*n / -8*n*n      : i-neighbours
 * After a row has been processed the pointer is at (i,j,n-1); adding 16
 * bytes brings it to (i,j+1,1).  After the j loop the pointer is at
 * (i,n-1,1); adding 2*8*n brings it to (i+1,1,1).
 *
 * All memory references stay inside the two cubes: loads use k-1 .. k+1
 * with k in [1,n-2], and i/j +- 1 with i,j in [1,n-2].
 *
 * Only interior elements are written; boundaries stay fixed.
 * GNU assembler, AT&T syntax, x86-64 System V (rdi, rsi, rdx, rcx).
 * Uses AVX (VEX 128/256-bit) and calls nothing.
 */

        .text
        .p2align 4

        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* args: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B              */
        movq    %rdx, %r8                 /* source array base           */
        movq    %rcx, %r9                 /* destination array base      */

        leaq    (,%rsi,8), %rbx           /* +row stride  = 8*n          */
        movq    %rbx, %r12
        negq    %r12                      /* -row stride  = -8*n         */
        movq    %rbx, %r14
        imulq   %rsi, %r14                /* +plane stride = 8*n*n       */
        movq    %r14, %r13
        negq    %r13                      /* -plane stride = -8*n*n      */
        leaq    -2(%rsi), %r15            /* elements per dimension      */
        leaq    (%rdi,%rdi), %rdi         /* total #sweeps = 2*tsteps    */

        vbroadcastsd .LC0(%rip), %ymm15   /* 0.125 in all 4 lanes        */

        .p2align 4
.Lsweep:
        leaq    8(%rbx,%r14), %r11        /* byte offset of element (1,1,1) */
        leaq    (%r8,%r11), %rax          /* src -> (1,1,1)              */
        leaq    (%r9,%r11), %rdx          /* dst -> (1,1,1)              */
        movq    %r15, %rcx                /* i countdown                 */
.Li_loop:
        movq    %r15, %rsi                /* j countdown                 */
.Lj_loop:
        movq    %r15, %r10
        shrq    $2, %r10                  /* # of 4-wide vector passes   */
        movq    %r15, %r11
        andq    $3, %r11                  /* scalar remainder            */
        testq   %r10, %r10
        je      .Ltail

        .p2align 4
.Lvec:
        vmovupd   (%rax), %ymm0           /* c  = Y[i][j][k]             */
        vmovupd   -8(%rax), %ymm1         /* km = Y[i][j][k-1]           */
        vmovupd   8(%rax), %ymm2          /* kp = Y[i][j][k+1]           */
        vmovupd   (%rax,%r12,1), %ymm3    /* jm = Y[i][j-1][k]           */
        vmovupd   (%rax,%rbx,1), %ymm4    /* jp = Y[i][j+1][k]           */
        vmovupd   (%rax,%r13,1), %ymm5    /* im = Y[i-1][j][k]           */
        vmovupd   (%rax,%r14,1), %ymm6    /* ip = Y[i+1][j][k]           */

        vaddpd    %ymm0, %ymm0, %ymm7     /* 2*c   (exact)               */
        vsubpd    %ymm7, %ymm2, %ymm2     /* kp - 2*c                    */
        vaddpd    %ymm1, %ymm2, %ymm2     /* + km                        */
        vmulpd    %ymm15,%ymm2, %ymm2     /* 0.125*(...)  (exact)        */

        vsubpd    %ymm7, %ymm4, %ymm4
        vaddpd    %ymm3, %ymm4, %ymm4
        vmulpd    %ymm15,%ymm4, %ymm4

        vsubpd    %ymm7, %ymm6, %ymm6
        vaddpd    %ymm5, %ymm6, %ymm6
        vmulpd    %ymm15,%ymm6, %ymm6

        vaddpd    %ymm2, %ymm0, %ymm0     /* c + t_k                     */
        vaddpd    %ymm4, %ymm0, %ymm0     /*   + t_j                     */
        vaddpd    %ymm6, %ymm0, %ymm0     /*   + t_i                     */
        vmovupd   %ymm0, (%rdx)

        addq      $32, %rax
        addq      $32, %rdx
        decq      %r10
        jnz       .Lvec

.Ltail:
        testq     %r11, %r11
        je        .Lrow_done

        .p2align 4
.Lscalar:
        vmovsd   (%rax), %xmm0
        vmovsd   -8(%rax), %xmm1
        vmovsd   8(%rax), %xmm2
        vmovsd   (%rax,%r12,1), %xmm3
        vmovsd   (%rax,%rbx,1), %xmm4
        vmovsd   (%rax,%r13,1), %xmm5
        vmovsd   (%rax,%r14,1), %xmm6

        vaddsd    %xmm0, %xmm0, %xmm7
        vsubsd    %xmm7, %xmm2, %xmm2
        vaddsd    %xmm1, %xmm2, %xmm2
        vmulsd    %xmm15,%xmm2, %xmm2

        vsubsd    %xmm7, %xmm4, %xmm4
        vaddsd    %xmm3, %xmm4, %xmm4
        vmulsd    %xmm15,%xmm4, %xmm4

        vsubsd    %xmm7, %xmm6, %xmm6
        vaddsd    %xmm5, %xmm6, %xmm6
        vmulsd    %xmm15,%xmm6, %xmm6

        vaddsd    %xmm2, %xmm0, %xmm0
        vaddsd    %xmm4, %xmm0, %xmm0
        vaddsd    %xmm6, %xmm0, %xmm0
        vmovsd    %xmm0, (%rdx)

        addq      $8, %rax
        addq      $8, %rdx
        decq      %r11
        jnz       .Lscalar

.Lrow_done:
        addq      $16, %rax               /* -> (i,j+1,1)                */
        addq      $16, %rdx
        decq      %rsi
        jnz       .Lj_loop

        leaq      (%rax,%rbx,2), %rax     /* -> (i+1,1,1)   (2*8*n)      */
        leaq      (%rdx,%rbx,2), %rdx
        decq      %rcx
        jnz       .Li_loop

        /* exchange source and destination for the next sweep             */
        movq      %r8, %r11
        movq      %r9, %r8
        movq      %r11, %r9
        decq      %rdi
        jnz       .Lsweep

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.LC0:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
