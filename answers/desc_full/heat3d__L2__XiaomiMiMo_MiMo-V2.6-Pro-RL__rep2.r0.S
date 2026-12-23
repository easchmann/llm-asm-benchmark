/* ------------------------------------------------------------------
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  System V AMD64 arguments:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  Layout:  element (i,j,k) lives at base[(i*n + j)*n + k]   (k contiguous)
 *
 *  One sweep writes only interior points 1 <= i,j,k <= n-2:
 *
 *      dst = src + 0.125*(src[i+1,j,k] - 2src[i,j,k] + src[i-1,j,k]
 *                        +src[i,j+1,k] - 2src[i,j,k] + src[i,j-1,k]
 *                        +src[i,j,k+1] - 2src[i,j,k] + src[i,j,k-1])
 *          = 0.125*( src[i+1,j,k] + src[i-1,j,k] + src[i,j+1,k]
 *                  + src[i,j-1,k] + src[i,j,k+1] + src[i,j,k-1]
 *                  + 2*src[i,j,k] )
 *
 *  tsteps of such steps are run, each consisting of an A->B sweep followed
 *  by a B->A sweep, i.e. 2*tsteps sweeps with the two planes swapped.
 *
 *  The k direction is contiguous, so one row (i,j) is processed with
 *  256 bit (AVX) packed doubles, falling back to 128 bit (SSE2) when the
 *  CPU/OS has no AVX+YMM support.  From the k pointer p of the row (i,j)
 *  the six neighbours are always inside the same row or at a fixed offset:
 *      p +- 8            (k +- 1)   -- always inside the row, so no masking
 *      p + iStride       (i +- 1),  iStride = n*n*8
 *      p + jStride       (j +- 1),  jStride = n*8
 *  hence SIB addressing (p + index) reaches the four row neighbours for free.
 *
 *  One vector computes:
 *      (p[-1]+p[+1]+p[+i]+p[-i]+p[+j]+p[-j]+2*p[0]) * 0.125
 *
 *  Register map (steady state):
 *    r12 = n-2        r13 = sweep counter        r14,r15 = plane bases
 *    r9  = +iStride   r10 = -iStride             r11 = +jStride  rdx = -jStride
 *    r8  = k pointer in src row    rcx = k pointer in dst row
 *    rdi = pre-chunk counter, rax = main loop counter, rsi = tail counter
 * ------------------------------------------------------------------ */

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

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        cmpq    $3, %rsi
        jl      .Lret
        cmpq    $1, %rdi
        jl      .Lret

        movq    %rdx, %r14              /* A: src / dst base (swapped) */
        movq    %rcx, %r15              /* B: dst / src base (swapped) */

        /* ---------- runtime CPU / OS check for AVX + YMM state ------ */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        andl    $0x1c000000, %ecx       /* bits 26 XSAVE, 27 OSXSAVE, 28 AVX */
        cmpl    $0x1c000000, %ecx
        jne     .Lsse
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XCR0 bits 1 (SSE) and 2 (YMM) */
        cmpl    $6, %eax
        jne     .Lsse

/* ==================================================================
 *  AVX kernel: 4 doubles per vector, 4 chunks per unrolled iteration
 * ================================================================== */
        movq    %rsi, %r11
        shlq    $3, %r11                /* r11 = n*8      (j row stride) */
        movq    %r11, %r9
        imulq   %rsi, %r9               /* r9  = n*n*8    (i row stride) */
        movq    %r9, %r10
        negq    %r10                    /* r10 = -iStride */
        movq    %r11, %rdx
        negq    %rdx                    /* rdx = -jStride */
        movq    %rsi, %r12
        subq    $2, %r12                /* r12 = n-2 */
        leaq    (%rdi,%rdi), %r13       /* r13 = 2*tsteps sweeps */

        vmovupd .LC0(%rip), %ymm15      /* 0.125 in every lane */

.Lavx_sweep:
        leaq    8(%r14,%r9), %r8
        addq    %r11, %r8               /* p = &src(1,1,1) */
        leaq    8(%r15,%r9), %rcx
        addq    %r11, %rcx              /* q = &dst(1,1,1) */

        movq    %r12, %rbx              /* i counter = n-2 */
.Lavx_i:
        movq    %r12, %rbp              /* j counter = n-2 */
.Lavx_j:
        /* per row:  rem = m & 3 ;  nchunks = (m-rem) >> 2 ;
           prechunks = nchunks & 3 ;  iters = nchunks >> 2          */
        movq    %r12, %rsi
        andq    $3, %rsi
        movq    %r12, %rax
        subq    %rsi, %rax
        shrq    $2, %rax                /* nchunks */
        movq    %rax, %rdi
        andq    $3, %rdi                /* leading single chunks */
        shrq    $2, %rax                /* unrolled iterations */

        testq   %rdi, %rdi
        je      .Lavx_pre_done
.Lavx_pre:
        vmovupd  -8(%r8), %ymm0
        vaddpd    8(%r8), %ymm0, %ymm0
        vaddpd    0(%r8,%r9), %ymm0, %ymm0
        vaddpd    0(%r8,%r10), %ymm0, %ymm0
        vaddpd    0(%r8,%r11), %ymm0, %ymm0
        vaddpd    0(%r8,%rdx), %ymm0, %ymm0
        vaddpd    0(%r8), %ymm0, %ymm0
        vaddpd    0(%r8), %ymm0, %ymm0
        vmulpd    %ymm15, %ymm0, %ymm0
        vmovupd   %ymm0, 0(%rcx)
        addq    $32, %r8
        addq    $32, %rcx
        decq    %rdi
        jne     .Lavx_pre
.Lavx_pre_done:

        testq   %rax, %rax
        je      .Lavx_main_done
.Lavx_main:
        /* ---- chunk 0 ------------------------------ */
        vmovupd  -8(%r8), %ymm0
        vaddpd    8(%r8), %ymm0, %ymm0
        vaddpd    0(%r8,%r9), %ymm0, %ymm0
        vaddpd    0(%r8,%r10), %ymm0, %ymm0
        vaddpd    0(%r8,%r11), %ymm0, %ymm0
        vaddpd    0(%r8,%rdx), %ymm0, %ymm0
        vaddpd    0(%r8), %ymm0, %ymm0
        vaddpd    0(%r8), %ymm0, %ymm0
        vmulpd    %ymm15, %ymm0, %ymm0
        vmovupd   %ymm0, 0(%rcx)
        /* ---- chunk 1 ------------------------------ */
        vmovupd  24(%r8), %ymm4
        vaddpd   40(%r8), %ymm4, %ymm4
        vaddpd   32(%r8,%r9), %ymm4, %ymm4
        vaddpd   32(%r8,%r10), %ymm4, %ymm4
        vaddpd   32(%r8,%r11), %ymm4, %ymm4
        vaddpd   32(%r8,%rdx), %ymm4, %ymm4
        vaddpd   32(%r8), %ymm4, %ymm4
        vaddpd   32(%r8), %ymm4, %ymm4
        vmulpd   %ymm15, %ymm4, %ymm4
        vmovupd  %ymm4, 32(%rcx)
        /* ---- chunk 2 ------------------------------ */
        vmovupd  56(%r8), %ymm8
        vaddpd   72(%r8), %ymm8, %ymm8
        vaddpd   64(%r8,%r9), %ymm8, %ymm8
        vaddpd   64(%r8,%r10), %ymm8, %ymm8
        vaddpd   64(%r8,%r11), %ymm8, %ymm8
        vaddpd   64(%r8,%rdx), %ymm8, %ymm8
        vaddpd   64(%r8), %ymm8, %ymm8
        vaddpd   64(%r8), %ymm8, %ymm8
        vmulpd   %ymm15, %ymm8, %ymm8
        vmovupd  %ymm8, 64(%rcx)
        /* ---- chunk 3 ------------------------------ */
        vmovupd  88(%r8), %ymm12
        vaddpd  104(%r8), %ymm12, %ymm12
        vaddpd   96(%r8,%r9), %ymm12, %ymm12
        vaddpd   96(%r8,%r10), %ymm12, %ymm12
        vaddpd   96(%r8,%r11), %ymm12, %ymm12
        vaddpd   96(%r8,%rdx), %ymm12, %ymm12
        vaddpd   96(%r8), %ymm12, %ymm12
        vaddpd   96(%r8), %ymm12, %ymm12
        vmulpd   %ymm15, %ymm12, %ymm12
        vmovupd  %ymm12, 96(%rcx)

        addq    $128, %r8
        addq    $128, %rcx
        decq    %rax
        jne     .Lavx_main
.Lavx_main_done:

        testq   %rsi, %rsi
        je      .Lavx_tail_done
.Lavx_tail:
        vmovsd  -8(%r8), %xmm0
        vaddsd   8(%r8), %xmm0, %xmm0
        vaddsd   0(%r8,%r9), %xmm0, %xmm0
        vaddsd   0(%r8,%r10), %xmm0, %xmm0
        vaddsd   0(%r8,%r11), %xmm0, %xmm0
        vaddsd   0(%r8,%rdx), %xmm0, %xmm0
        vaddsd   0(%r8), %xmm0, %xmm0
        vaddsd   0(%r8), %xmm0, %xmm0
        vmulsd   %xmm15, %xmm0, %xmm0
        vmovsd   %xmm0, 0(%rcx)
        addq    $8, %r8
        addq    $8, %rcx
        decq    %rsi
        jne     .Lavx_tail
.Lavx_tail_done:

        addq    $16, %r8                /* k=1 of next row in this plane */
        addq    $16, %rcx
        decq    %rbp
        jne     .Lavx_j

        leaq    (%r8,%r11,2), %r8       /* (i,n-1,1) -> (i+1,1,1) */
        leaq    (%rcx,%r11,2), %rcx
        decq    %rbx
        jne     .Lavx_i

        movq    %r14, %rax              /* swap src and dst */
        movq    %r15, %r14
        movq    %rax, %r15
        decq    %r13
        jne     .Lavx_sweep

        vzeroupper
        jmp     .Lret

/* ==================================================================
 *  SSE2 kernel: 2 doubles per vector, 4 chunks per unrolled iteration
 * ================================================================== */
.Lsse:
        movq    %rsi, %r11
        shlq    $3, %r11                /* r11 = n*8 */
        movq    %r11, %r9
        imulq   %rsi, %r9               /* r9  = n*n*8 */
        movq    %r9, %r10
        negq    %r10
        movq    %r11, %rdx
        negq    %rdx
        movq    %rsi, %r12
        subq    $2, %r12                /* n-2 */
        leaq    (%rdi,%rdi), %r13       /* 2*tsteps */

        movupd  .LC0(%rip), %xmm15      /* 0.125 */

.Lsse_sweep:
        leaq    8(%r14,%r9), %r8
        addq    %r11, %r8               /* &src(1,1,1) */
        leaq    8(%r15,%r9), %rcx
        addq    %r11, %rcx              /* &dst(1,1,1) */

        movq    %r12, %rbx              /* i counter */
.Lsse_i:
        movq    %r12, %rbp              /* j counter */
.Lsse_j:
        /* rem = m & 1 ; nchunks = (m-rem) >> 1 ;
           prechunks = nchunks & 3 ; iters = nchunks >> 2 */
        movq    %r12, %rsi
        andq    $1, %rsi
        movq    %r12, %rax
        subq    %rsi, %rax
        shrq    $1, %rax                /* nchunks */
        movq    %rax, %rdi
        andq    $3, %rdi
        shrq    $2, %rax

        testq   %rdi, %rdi
        je      .Lsse_pre_done
.Lsse_pre:
        movupd  -8(%r8), %xmm0
        addpd    8(%r8), %xmm0
        addpd    0(%r8,%r9), %xmm0
        addpd    0(%r8,%r10), %xmm0
        addpd    0(%r8,%r11), %xmm0
        addpd    0(%r8,%rdx), %xmm0
        addpd    0(%r8), %xmm0
        addpd    0(%r8), %xmm0
        mulpd   %xmm15, %xmm0
        movupd  %xmm0, 0(%rcx)
        addq    $16, %r8
        addq    $16, %rcx
        decq    %rdi
        jne     .Lsse_pre
.Lsse_pre_done:

        testq   %rax, %rax
        je      .Lsse_main_done
.Lsse_main:
        /* ---- chunk 0 ------------------------------ */
        movupd  -8(%r8), %xmm0
        addpd    8(%r8), %xmm0
        addpd    0(%r8,%r9), %xmm0
        addpd    0(%r8,%r10), %xmm0
        addpd    0(%r8,%r11), %xmm0
        addpd    0(%r8,%rdx), %xmm0
        addpd    0(%r8), %xmm0
        addpd    0(%r8), %xmm0
        mulpd   %xmm15, %xmm0
        movupd  %xmm0, 0(%rcx)
        /* ---- chunk 1 ------------------------------ */
        movupd   8(%r8), %xmm4
        addpd   24(%r8), %xmm4
        addpd   16(%r8,%r9), %xmm4
        addpd   16(%r8,%r10), %xmm4
        addpd   16(%r8,%r11), %xmm4
        addpd   16(%r8,%rdx), %xmm4
        addpd   16(%r8), %xmm4
        addpd   16(%r8), %xmm4
        mulpd   %xmm15, %xmm4
        movupd  %xmm4, 16(%rcx)
        /* ---- chunk 2 ------------------------------ */
        movupd  24(%r8), %xmm8
        addpd   40(%r8), %xmm8
        addpd   32(%r8,%r9), %xmm8
        addpd   32(%r8,%r10), %xmm8
        addpd   32(%r8,%r11), %xmm8
        addpd   32(%r8,%rdx), %xmm8
        addpd   32(%r8), %xmm8
        addpd   32(%r8), %xmm8
        mulpd   %xmm15, %xmm8
        movupd  %xmm8, 32(%rcx)
        /* ---- chunk 3 ------------------------------ */
        movupd  40(%r8), %xmm12
        addpd   56(%r8), %xmm12
        addpd   48(%r8,%r9), %xmm12
        addpd   48(%r8,%r10), %xmm12
        addpd   48(%r8,%r11), %xmm12
        addpd   48(%r8,%rdx), %xmm12
        addpd   48(%r8), %xmm12
        addpd   48(%r8), %xmm12
        mulpd   %xmm15, %xmm12
        movupd  %xmm12, 48(%rcx)

        addq    $64, %r8
        addq    $64, %rcx
        decq    %rax
        jne     .Lsse_main
.Lsse_main_done:

        testq   %rsi, %rsi
        je      .Lsse_tail_done
.Lsse_tail:
        movsd   -8(%r8), %xmm0
        addsd    8(%r8), %xmm0
        addsd    0(%r8,%r9), %xmm0
        addsd    0(%r8,%r10), %xmm0
        addsd    0(%r8,%r11), %xmm0
        addsd    0(%r8,%rdx), %xmm0
        addsd    0(%r8), %xmm0
        addsd    0(%r8), %xmm0
        mulsd   %xmm15, %xmm0
        movsd   %xmm0, 0(%rcx)
        addq    $8, %r8
        addq    $8, %rcx
        decq    %rsi
        jne     .Lsse_tail
.Lsse_tail_done:

        addq    $16, %r8
        addq    $16, %rcx
        decq    %rbp
        jne     .Lsse_j

        leaq    (%r8,%r11,2), %r8
        leaq    (%rcx,%r11,2), %rcx
        decq    %rbx
        jne     .Lsse_i

        movq    %r14, %rax
        movq    %r15, %r14
        movq    %rax, %r15
        decq    %r13
        jne     .Lsse_sweep

/* ================================================================== */
.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section        .rodata, "a", @progbits
        .p2align 5
.LC0:
        .double 0.125
        .double 0.125
        .double 0.125
        .double 0.125
