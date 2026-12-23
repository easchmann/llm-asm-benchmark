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
 *   rdi = remaining time steps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *   rax = current source pointer
 *   r8  = current write pointer
 *   r9  = &base[n] (scratch)
 *   r10 = vector loop limit (exclusive)
 *   r11 = scalar loop limit (exclusive)
 *   ymm15 = broadcast 3.0 (kept across the whole call)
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
        /* ymm15 = 3.0 broadcast to all lanes; used by both vector and scalar divides */
        vbroadcastsd    ymm15, .Lthree(%rip)

.Ltstep:
        /* ---------------- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------------- */
        lea     rax, [rdx + 8]          /* rax = &A[1]                    */
        lea     r9,  [rdx + rsi*8]      /* r9  = &A[n]                    */
        lea     r10, [r9 - 32]          /* vector loop limit (exclusive): */
                                        /* last vector chunk starts at A[n-5], */
                                        /* covers indices n-5 .. n-2           */
        lea     r11, [r9 - 8]           /* scalar loop limit (exclusive):      */
                                        /* scalar loop runs while p < A[n-1],  */
                                        /* i.e. covers indices 1 .. n-2        */
        lea     r8,  [rcx + 8]          /* write pointer, &B[1]                */

.Lvec1:
        cmp     rax, r10
        jae     .Ltail1
        vmovupd ymm0, [rax - 8]         /* A[i-1 .. i+2] */
        vmovupd ymm1, [rax]             /* A[i   .. i+3] */
        vaddpd  ymm0, ymm0, ymm1
        vmovupd ymm1, [rax + 8]         /* A[i+1 .. i+4] */
        vaddpd  ymm0, ymm0, ymm1
        vdivpd  ymm0, ymm0, ymm15
        vmovupd [r8], ymm0
        add     rax, 32
        add     r8,  32
        jmp     .Lvec1

.Ltail1:
        cmp     rax, r11                /* scalar remainder: while (&A[i] < &A[n-1]) */
        jae     .Lpass2
        vmovsd  xmm0, [rax - 8]
        vaddsd  xmm0, xmm0, [rax]
        vaddsd  xmm0, xmm0, [rax + 8]
        vdivsd  xmm0, xmm0, xmm15
        vmovsd  [r8], xmm0
        add     rax, 8
        add     r8,  8
        jmp     .Ltail1

        /* ---------------- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------------- */
.Lpass2:
        lea     rax, [rcx + 8]          /* read pointer, &B[1]            */
        lea     r9,  [rcx + rsi*8]      /* &B[n]                          */
        lea     r10, [r9 - 32]          /* vector loop limit (exclusive)  */
        lea     r11, [r9 - 8]           /* scalar loop limit (exclusive)  */
        lea     r8,  [rdx + 8]          /* write pointer, &A[1]           */

.Lvec2:
        cmp     rax, r10
        jae     .Ltail2
        vmovupd ymm0, [rax - 8]         /* B[i-1 .. i+2] */
        vmovupd ymm1, [rax]             /* B[i   .. i+3] */
        vaddpd  ymm0, ymm0, ymm1
        vmovupd ymm1, [rax + 8]         /* B[i+1 .. i+4] */
        vaddpd  ymm0, ymm0, ymm1
        vdivpd  ymm0, ymm0, ymm15
        vmovupd [r8], ymm0
        add     rax, 32
        add     r8,  32
        jmp     .Lvec2

.Ltail2:
        cmp     rax, r11
        jae     .Lnext
        vmovsd  xmm0, [rax - 8]
        vaddsd  xmm0, xmm0, [rax]
        vaddsd  xmm0, xmm0, [rax + 8]
        vdivsd  xmm0, xmm0, xmm15
        vmovsd  [r8], xmm0
        add     rax, 8
        add     r8,  8
        jmp     .Ltail2

.Lnext:
        dec     rdi
        jne     .Ltstep
        vzeroupper
        ret

        .size   jacobi1d, . - jacobi1d
