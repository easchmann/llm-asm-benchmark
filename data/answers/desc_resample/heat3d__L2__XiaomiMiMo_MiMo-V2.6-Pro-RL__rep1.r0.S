/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * One "step" consists of two half-updates:
 *     B[int] = A[int] + 0.125*(D_i A + D_j A + D_k A)
 *     A[int] = B[int] + 0.125*(D_i B + D_j B + D_k B)
 * so we simply perform 2*tsteps half-updates, alternating source and
 * destination.  Only interior points (1..n-2 in each dimension) are stored.
 *
 * Element (i,j,k) lives at A[(i*n+j)*n + k], i.e. the k direction is
 * contiguous.  Vectors of 4 doubles (256 bit) are processed along k.
 *
 * Algorithm used inside the loops (mathematically identical to the
 * definition above):
 *     out = 0.125 * ( A(i+1)+A(i-1)+A(j+1)+A(j-1)+A(k+1)+A(k-1) + 2*A )
 *
 * Register assignment
 *   r8  = source array base          r9  = destination array base
 *   rbp = dest - source (byte delta applied to every source address)
 *   r13 = +n*8  (j stride, bytes)    r12 = -n*8
 *   r14 = +n*n*8 (i stride, bytes)   r10 = -n*n*8
 *   r15 = n-2   (loop trip counts)
 *   rbx = 2*tsteps (half-update counter)
 *   rdi = i counter   rcx = j counter   rdx = k counter
 *   rsi = src pointer to (i,1,1)     rax = src pointer to (i,j,1)
 *   r11 = src pointer to (i,j,ks)
 */

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- strides in bytes ---------- */
        leaq    0(,%rsi,8), %r13            /* +n*8   : j stride          */
        movq    %rsi, %rax
        imulq   %rsi, %rax                  /* n*n                       */
        leaq    0(,%rax,8), %r14            /* +n*n*8 : i stride          */
        movq    %r13, %r12
        negq    %r12                        /* -n*8                      */
        movq    %r14, %r10
        negq    %r10                        /* -n*n*8                    */

        leaq    -2(%rsi), %r15              /* n-2  (trip count)          */
        leaq    (%rdi,%rdi), %rbx           /* 2*tsteps half-updates      */

        movq    %rdx, %r8                   /* source (A)                 */
        movq    %rcx, %r9                   /* dest   (B)                 */
        movq    %rcx, %rbp
        subq    %rdx, %rbp                  /* rbp = dest - source        */

        .p2align 4
.Lstep:
        /* rsi <- source element (1,1,1)  : offset (n*n + n + 1)*8       */
        leaq    8(%r14,%r13), %rax
        leaq    (%r8,%rax), %rsi
        movq    %r15, %rdi                  /* i counter                  */

        .p2align 4
.Liloop:
        movq    %rsi, %rax                  /* rax -> source (i,1,1)      */
        addq    %r14, %rsi                  /* next i plane               */
        movq    %r15, %rcx                  /* j counter                  */

        .p2align 4
.Ljloop:
        movq    %rax, %r11                  /* r11 -> source (i,j,1)      */
        addq    %r13, %rax                  /* next j line                */
        movq    %r15, %rdx
        shrq    $2, %rdx                    /* number of 4-wide blocks    */
        je      .Ltail

        .p2align 4
.Lvloop:
        vmovupd (%r11), %ymm0               /* cur  (i,j,ks..ks+3)        */
        vmovupd -8(%r11), %ymm1             /* k-1                        */
        vmovupd 8(%r11), %ymm2              /* k+1                        */
        vmovupd (%r11,%r14), %ymm3          /* i+1                        */
        vmovupd (%r11,%r10), %ymm4          /* i-1                        */
        vmovupd (%r11,%r13), %ymm5          /* j+1                        */
        vmovupd (%r11,%r12), %ymm6          /* j-1                        */

        vaddpd  %ymm1, %ymm2, %ymm7         /* k+ + k-                    */
        vaddpd  %ymm3, %ymm4, %ymm8         /* i+ + i-                    */
        vaddpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm5, %ymm6, %ymm8         /* j+ + j-                    */
        vaddpd  %ymm8, %ymm7, %ymm7         /* sum of six neighbours      */
        vaddpd  %ymm0, %ymm0, %ymm8         /* 2*cur                      */
        vaddpd  %ymm8, %ymm7, %ymm7         /* sum6 + 2*cur               */
        vmulpd  .Lc0125(%rip), %ymm7, %ymm7 /* * 0.125                    */
        vmovupd %ymm7, (%r11,%rbp)          /* store to dest              */

        addq    $32, %r11
        decq    %rdx
        jnz     .Lvloop

.Ltail:
        movq    %r15, %rdx
        andq    $3, %rdx                    /* remaining 0..3 elements    */
        je      .Ljnext

        .p2align 4
.Lsloop:
        vmovsd  (%r11), %xmm0
        vmovsd  -8(%r11), %xmm1
        vmovsd  8(%r11), %xmm2
        vmovsd  (%r11,%r14), %xmm3
        vmovsd  (%r11,%r10), %xmm4
        vmovsd  (%r11,%r13), %xmm5
        vmovsd  (%r11,%r12), %xmm6

        vaddsd  %xmm1, %xmm2, %xmm7
        vaddsd  %xmm3, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm5, %xmm6, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm0, %xmm0, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  .Lc0125(%rip), %xmm7, %xmm7
        vmovsd  %xmm7, (%r11,%rbp)

        addq    $8, %r11
        decq    %rdx
        jnz     .Lsloop

.Ljnext:
        decq    %rcx
        jnz     .Ljloop
        decq    %rdi
        jnz     .Liloop

        /* ---- half-update finished: swap source and destination ---- */
        xchgq   %r8, %r9
        negq    %rbp
        decq    %rbx
        jnz     .Lstep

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
.Lc0125:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
