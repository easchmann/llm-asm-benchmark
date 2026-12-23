/* heat3d.s -- x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *
 *   void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays with element (i,j,k) at ((i*n)+j)*n + k,
 * i.e. the last index (k) is the contiguous one.
 *
 * One tstep performs two half sweeps over the interior (1..n-2 per dim):
 *     B <- A + 0.125*(D_i A + D_j A + D_k A)
 *     A <- B + 0.125*(D_i B + D_j B + D_k B)
 * where D_i X = X[i+1,j,k] - 2*X[i,j,k] + X[i-1,j,k], likewise for j and k.
 * Boundary elements are never stored to.
 *
 * Nothing is called, so all registers are usable; callee-saved registers
 * are still preserved as required.
 *
 * Register allocation:
 *   rdx      : remaining half sweeps = 2*tsteps
 *   r8 / r9  : base pointers of the two arrays (swapped every half sweep)
 *   r15      : +si = 8*n*n        r12 : -si
 *   r14      : +sj = 8*n          r11 : -sj
 *   r13      : cnt = n-2
 *   rbx      : &src[i,j,k] (current k)      rbp : &dst[i,j,k]
 *   rdi / rsi: i / j loop counters
 *   rax / r10: k vector-chunk / k scalar-tail counters
 *   ymm0-7,9-11 : stencil temporaries   ymm8 = 0.125
 *
 * Addresses are always formed with base+index registers, so no 32-bit
 * displacement limit applies to large n.
 */

        .text
        .p2align 4,,15
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, %r8                 /* r8 = array A base */
        movq    %rcx, %r9                 /* r9 = array B base */

        leaq    (%rdi,%rdi), %rdx         /* rdx = 2 * tsteps half sweeps */
        leaq    -2(%rsi), %r13            /* r13 = cnt = n-2 */
        leaq    (,%rsi,8), %r14           /* r14 = +sj = 8*n   (j stride)  */
        movq    %r14, %r15
        imulq   %rsi, %r15                /* r15 = +si = 8*n*n (i stride)  */
        movq    %r14, %r11
        negq    %r11                      /* r11 = -sj */
        movq    %r15, %r12
        negq    %r12                      /* r12 = -si */

        vmovupd .LC0(%rip), %ymm8         /* 0.125 (4 doubles) */

        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Lhalf:                                   /* one half sweep: dst <- f(src) */
        movq    %r15, %rax
        addq    %r14, %rax
        addq    $8, %rax                  /* byte offset of element (1,1,1) */
        leaq    (%r8,%rax), %rbx          /* rbx = &src[1][1][1] */
        leaq    (%r9,%rax), %rbp          /* rbp = &dst[1][1][1] */
        movq    %r13, %rdi                /* i counter = n-2 */

.Li:
        movq    %r13, %rsi                /* j counter = n-2 */

.Lj:
        movq    %r13, %rax
        movq    %r13, %r10
        shrq    $2, %rax                  /* number of 4-wide k chunks */
        andq    $3, %r10                  /* number of scalar leftovers */
        testq   %rax, %rax
        je      .Lscalar

        .p2align 4
.Lvloop:
        vmovupd (%rbx), %ymm0             /* center   X[i  ][j  ][k  ] */
        vmovupd (%rbx,%r15), %ymm1        /* i+1      X[i+1][j  ][k  ] */
        vmovupd (%rbx,%r12), %ymm2        /* i-1      X[i-1][j  ][k  ] */
        vmovupd (%rbx,%r14), %ymm3        /* j+1      X[i  ][j+1][k  ] */
        vmovupd (%rbx,%r11), %ymm4        /* j-1      X[i  ][j-1][k  ] */
        vmovupd 8(%rbx), %ymm5            /* k+1      X[i  ][j  ][k+1] */
        vmovupd -8(%rbx), %ymm6           /* k-1      X[i  ][j  ][k-1] */

        vaddpd  %ymm0, %ymm0, %ymm7       /* 2*center */
        vsubpd  %ymm7, %ymm1, %ymm9       /* i+1 - 2c */
        vaddpd  %ymm2, %ymm9, %ymm9       /* ... + i-1                 : D_i */
        vsubpd  %ymm7, %ymm3, %ymm10      /* j+1 - 2c */
        vaddpd  %ymm4, %ymm10, %ymm10     /* ... + j-1                 : D_j */
        vsubpd  %ymm7, %ymm5, %ymm11      /* k+1 - 2c */
        vaddpd  %ymm6, %ymm11, %ymm11     /* ... + k-1                 : D_k */
        vaddpd  %ymm10, %ymm9, %ymm9      /* D_i + D_j */
        vaddpd  %ymm11, %ymm9, %ymm9      /* + D_k */
        vmulpd  %ymm8, %ymm9, %ymm9       /* 0.125 * (...) */
        vaddpd  %ymm0, %ymm9, %ymm9       /* center + ... */
        vmovupd %ymm9, (%rbp)

        addq    $32, %rbx
        addq    $32, %rbp
        decq    %rax
        jne     .Lvloop

.Lscalar:
        testq   %r10, %r10
        je      .Lrowdone

        .p2align 4
.Lsloop:
        movsd   (%rbx), %xmm0              /* center */
        movsd   (%rbx,%r15), %xmm1         /* i+1 */
        movsd   (%rbx,%r12), %xmm2         /* i-1 */
        movsd   (%rbx,%r14), %xmm3         /* j+1 */
        movsd   (%rbx,%r11), %xmm4         /* j-1 */
        movsd   8(%rbx), %xmm5             /* k+1 */
        movsd   -8(%rbx), %xmm6            /* k-1 */

        movapd  %xmm0, %xmm7
        addsd   %xmm0, %xmm7               /* 2*center */
        subsd   %xmm7, %xmm1               /* i+1 - 2c */
        addsd   %xmm2, %xmm1
        subsd   %xmm7, %xmm3
        addsd   %xmm4, %xmm3
        subsd   %xmm7, %xmm5
        addsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm1
        addsd   %xmm5, %xmm1
        mulsd   %xmm8, %xmm1               /* 0.125 (low lane of ymm8) */
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rbp)

        addq    $8, %rbx
        addq    $8, %rbp
        decq    %r10
        jne     .Lsloop

.Lrowdone:
        addq    %r14, %rbx                 /* (i,j,1) -> (i,j+1,1) */
        addq    %r14, %rbp
        decq    %rsi
        jne     .Lj

        leaq    (%rbx,%r14,2), %rbx        /* (i,n-1,1) -> (i+1,1,1) */
        leaq    (%rbp,%r14,2), %rbp
        decq    %rdi
        jne     .Li

        xchg    %r8, %r9                   /* swap source and destination */
        decq    %rdx
        jne     .Lhalf

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.LC0:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125

        .section .note.GNU-stack,"",@progbits
