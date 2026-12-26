/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * 3-point Jacobi stencil over tsteps time steps. Each time step does:
 *   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for the same points
 * A[0], A[n-1], B[0], B[n-1] are boundary values and never written.
 *
 * System V AMD64, GNU as, AT&T syntax. Uses AVX (no AVX-512).
 *
 * Register usage (all caller-saved, nothing needs to be preserved):
 *   %rdi = remaining time steps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 *   %rax = current source pointer
 *   %r8  = current write pointer
 *   %r9  = &base[n] (scratch)
 *   %r10 = vector loop limit (exclusive)
 *   %r11 = scalar loop limit (exclusive)
 *   %ymm15 = broadcast 3.0 (kept across the whole call)
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

        .section .rodata
        .align  32
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .text
jacobi1d:
        /* %ymm15 = 3.0 broadcast to all lanes; used by vector and scalar divides */
        vbroadcastsd    .Lthree(%rip), %ymm15

.Ltstep:
        /* ---------------- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------------- */
        lea     8(%rdx), %rax           /* %rax = &A[1]                */
        lea     (%rdx,%rsi,8), %r9      /* %r9  = &A[n]                */
        lea     -32(%r9), %r10          /* vector loop limit (exclusive):    */
                                        /* last vector chunk starts at A[n-5], */
                                        /* covers indices n-5 .. n-2          */
        lea     -8(%r9), %r11           /* scalar loop limit (exclusive):    */
                                        /* scalar loop runs while p < A[n-1], */
                                        /* i.e. covers indices 1 .. n-2       */
        lea     8(%rcx), %r8            /* write pointer, &B[1]        */

.Lvec1:
        cmp     %r10, %rax
        jae     .Ltail1
        vmovupd -8(%rax), %ymm0         /* A[i-1 .. i+2] */
        vmovupd (%rax), %ymm1           /* A[i   .. i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax), %ymm1          /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        add     $32, %rax
        add     $32, %r8
        jmp     .Lvec1

.Ltail1:
        cmp     %r11, %rax              /* scalar remainder: while (&A[i] < &A[n-1]) */
        jae     .Lpass2
        vmovsd  -8(%rax), %xmm0
        vaddsd  (%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        add     $8, %rax
        add     $8, %r8
        jmp     .Ltail1

        /* ---------------- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------------- */
.Lpass2:
        lea     8(%rcx), %rax           /* read pointer, &B[1]         */
        lea     (%rcx,%rsi,8), %r9      /* &B[n]                       */
        lea     -32(%r9), %r10          /* vector loop limit (exclusive) */
        lea     -8(%r9), %r11           /* scalar loop limit (exclusive) */
        lea     8(%rdx), %r8            /* write pointer, &A[1]        */

.Lvec2:
        cmp     %r10, %rax
        jae     .Ltail2
        vmovupd -8(%rax), %ymm0         /* B[i-1 .. i+2] */
        vmovupd (%rax), %ymm1           /* B[i   .. i+3] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rax), %ymm1          /* B[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        add     $32, %rax
        add     $32, %r8
        jmp     .Lvec2

.Ltail2:
        cmp     %r11, %rax
        jae     .Lnext
        vmovsd  -8(%rax), %xmm0
        vaddsd  (%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        add     $8, %rax
        add     $8, %r8
        jmp     .Ltail2

.Lnext:
        dec     %rdi
        jne     .Ltstep
        vzeroupper
        ret

        .size   jacobi1d, . - jacobi1d
