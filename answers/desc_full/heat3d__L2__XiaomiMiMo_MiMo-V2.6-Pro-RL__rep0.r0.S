/* heat3d.s
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n row-major arrays: element (i,j,k) is at
 * ((i*n)+j)*n + k.  For every tstep the interior points (1 <= i,j,k <= n-2)
 * are updated twice:
 *      B = A + 0.125*(D_i A + D_j A + D_k A)
 *      A = B + 0.125*(D_i B + D_j B + D_k B)
 * with D_i X = X(i+1,j,k) - 2 X(i,j,k) + X(i-1,j,k) (analogous for j,k).
 * Boundary elements are never written.
 *
 * Implementation: every half-step scans (i,j) and processes a whole row
 * (k = 1 .. n-2) with 256-bit AVX vectors, plus a scalar residue of
 * (n-2) & 3 elements.  All neighbour reads stay inside the same row for the
 * k-direction and inside the array for the i/j-directions, so no element is
 * ever accessed out of bounds and no masking is needed.
 *
 * Registers (x86-64 System V):
 *   rsi = n                        rdi = number of half steps (2*tsteps)
 *   r13 = source base              r14 = destination base (swapped per half step)
 *   r10 = source row pointer       r11 = destination row pointer
 *   rax =  8*n (j+ offset)         rbp = -8*n (j- offset)
 *   rcx =  8*n*n (i+ offset)       rdx = -8*n*n (i- offset)
 *   rbx = 8*((n-2) & ~3) (AVX part of a row, in bytes)
 *   r15 = (n-2) & 3 (scalar residue length)
 *   r8 = i counter                 r9 = j counter      r12 = scratch
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, %r13                  /* source base      = A (first)  */
        movq    %rcx, %r14                  /* destination base = B (first)  */
        addq    %rdi, %rdi                  /* rdi = 2*tsteps half steps     */

        /* byte strides for the j and i directions */
        leaq    0(,%rsi,8), %rax            /* rax =  8*n     */
        movq    %rax, %rbp
        negq    %rbp                        /* rbp = -8*n     */
        movq    %rsi, %rcx
        imulq   %rsi, %rcx                  /* rcx = n*n      */
        leaq    0(,%rcx,8), %rcx            /* rcx =  8*n*n   */
        movq    %rcx, %rdx
        negq    %rdx                        /* rdx = -8*n*n   */

        /* interior length along k : L = n - 2 */
        movq    %rsi, %rbx
        subq    $2, %rbx                    /* rbx = L          */
        movq    %rbx, %r15
        andq    $3, %r15                    /* r15 = L & 3 (scalar residue)  */
        andq    $-4, %rbx
        leaq    0(,%rbx,8), %rbx            /* rbx = 8*(L & ~3) (AVX bytes)  */

        vmovups .LC0(%rip), %ymm10          /* ymm10 = [0.125] x 8           */

        .p2align 4
.Lphase:
        /* --- begin of one half step ------------------------------------ */
        movq    %rsi, %r8
        subq    $2, %r8                     /* i counter = n-2               */
        leaq    8(%rax,%rcx), %r12          /* byte offset of (1,1,1)        */
        leaq    (%r13,%r12), %r10           /* source row ptr      (k = 1)   */
        leaq    (%r14,%r12), %r11           /* destination row ptr (k = 1)   */

.Li_loop:
        movq    %rsi, %r9
        subq    $2, %r9                     /* j counter = n-2               */

        .p2align 4
.Lj_loop:
        leaq    (%r10,%rbx), %r12           /* end of the vectorised part    */
        cmpq    %r12, %r10
        jae     .Ltail                      /* row shorter than 4 elements   */

        .p2align 4
.Lvec_loop:
        vmovupd (%r10), %ymm0               /* A(i,j,k)                      */
        vmovupd 8(%r10), %ymm1              /* A(i,j,k+1)                    */
        vmovupd -8(%r10), %ymm2             /* A(i,j,k-1)                    */
        vmovupd (%r10,%rax), %ymm3          /* A(i,j+1,k)                    */
        vmovupd (%r10,%rbp), %ymm4          /* A(i,j-1,k)                    */
        vmovupd (%r10,%rcx), %ymm5          /* A(i+1,j,k)                    */
        vmovupd (%r10,%rdx), %ymm6          /* A(i-1,j,k)                    */

        vaddpd  %ymm0, %ymm0, %ymm9         /* 2*A(i,j,k)                    */
        vsubpd  %ymm9, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5         /* D_i                           */
        vsubpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* D_j                           */
        vsubpd  %ymm9, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1         /* D_k                           */
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm1, %ymm5, %ymm5         /* D_i + D_j + D_k               */
        vmulpd  %ymm10, %ymm5, %ymm5        /* 0.125 * (...)                 */
        vaddpd  %ymm0, %ymm5, %ymm5         /* + A(i,j,k)                    */
        vmovupd %ymm5, (%r11)

        addq    $32, %r10
        addq    $32, %r11
        cmpq    %r12, %r10
        jb      .Lvec_loop

.Ltail:
        movq    %r15, %r12
        testq   %r12, %r12
        je      .Lrow_done

        .p2align 4
.Lscalar:
        vmovsd  0(%r10), %xmm0
        vmovsd  8(%r10), %xmm1
        vmovsd  -8(%r10), %xmm2
        vmovsd  0(%r10,%rax), %xmm3
        vmovsd  0(%r10,%rbp), %xmm4
        vmovsd  0(%r10,%rcx), %xmm5
        vmovsd  0(%r10,%rdx), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7         /* 2*A(i,j,k)                    */
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5         /* D_i                           */
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3         /* D_j                           */
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1         /* D_k                           */
        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vmulsd  .LC0(%rip), %xmm5, %xmm5    /* 0.125 * (...)                 */
        vaddsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, 0(%r11)

        addq    $8, %r10
        addq    $8, %r11
        decq    %r12
        jne     .Lscalar

.Lrow_done:
        /* r10/r11 now address k = n-1 of this row; +16 bytes = 2 elements
           brings them to k = 1 of the next j row (8n - 8*(n-2) = 16)        */
        addq    $16, %r10
        addq    $16, %r11
        decq    %r9
        jne     .Lj_loop

        /* last row of the plane is finished: move to j = 1 of the next i
           plane, i.e. 8*n*n - (n-2)*8*n = 16*n = 2*(8*n) bytes             */
        addq    %rax, %r10
        addq    %rax, %r10
        addq    %rax, %r11
        addq    %rax, %r11
        decq    %r8
        jne     .Li_loop

        /* swap source and destination for the next half step               */
        xchgq   %r13, %r14
        decq    %rdi
        jne     .Lphase

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.LC0:
        .double 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
