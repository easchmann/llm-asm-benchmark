/* call-id: 714562 */
/* void fft(long n, const double *tw, const double *x, double *y)
 *
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Iterative radix-2 decimation-in-time FFT.
 *
 *   pass 1 : y[2p]   = x[t] + x[t + n/2]
 *            y[2p+1] = x[t] - x[t + n/2]      with t = bitrev_{L-1}(p)
 *            (this is the bit-reversal permutation fused with the len=2 stage)
 *
 *   then for len = 4, 8, ... n:
 *            half = len/2,  step = n/len
 *            for every block of len consecutive outputs, for k < half:
 *                 w  = tw[k*step]
 *                 u  = y[i+k],  v = y[i+k+half]*w
 *                 y[i+k] = u+v,  y[i+k+half] = u-v
 *
 * Two complex numbers (4 doubles) are handled per vector iteration;
 * half >= 2 for every stage of the loop, so no scalar tail is needed.
 * Only SSE2/AVX instructions are used (no AVX2-only, no FMA, no AVX-512).
 */

        .text
        .globl  fft
        .type   fft, @function
        .p2align 4
fft:
        cmpq    $1, %rdi
        jne     .Lbig

        /* n == 1 : y[0] = x[0] */
        vmovupd (%rdx), %xmm0
        vmovupd %xmm0, (%rcx)
        ret

.Lbig:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

/* ------------------------------------------------------------------ */
/* pass 1: bit-reversed gather fused with the first (len = 2) stage    */
/* ------------------------------------------------------------------ */
        movq    %rdi, %r8
        shrq    $1, %r8                 /* h    = n/2  (loop count)     */
        movq    %r8, %r9
        shlq    $4, %r9                 /* off  = (n/2)*16 bytes        */
        movq    %rdi, %r11
        shrq    $2, %r11                /* top  = n/4 (msb of L-1 bits) */
        xorl    %r10d, %r10d            /* t    = 0                     */
        movq    %r8, %rbx               /* counter                      */
        movq    %rcx, %rax              /* out  = y                     */

        .p2align 4
.Lp1:
        movq    %r10, %r12
        shlq    $4, %r12
        addq    %rdx, %r12              /* &x[t]                        */
        vmovupd (%r12), %xmm0           /* a = x[t]                     */
        vmovupd (%r12,%r9), %xmm1       /* b = x[t + n/2]               */
        vaddpd  %xmm1, %xmm0, %xmm2     /* a + b                        */
        vsubpd  %xmm1, %xmm0, %xmm3     /* a - b                        */
        vinsertf128 $1, %xmm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rax)           /* y[2p], y[2p+1]               */
        addq    $32, %rax

        /* bit-reversed increment of t over L-1 bits */
        movq    %r11, %r14
        .p2align 4
.Linc:
        testq   %r14, %r10
        jz      .Lset
        xorq    %r14, %r10
        shrq    $1, %r14
        jmp     .Linc
.Lset:
        orq     %r14, %r10

        decq    %rbx
        jnz     .Lp1

/* ------------------------------------------------------------------ */
/* remaining stages: len = 4, 8, ..., n                                */
/* ------------------------------------------------------------------ */
        shlq    $4, %rdi                /* ybytes = n*16                */
        leaq    (%rcx,%rdi), %rdx       /* yend                         */
        movq    %rdi, %r10
        shrq    $2, %r10                /* stepb = (n/4)*16  (len = 4)  */
        movl    $64, %r8d               /* lenb  = 4*16                 */

        .p2align 4
.Lstage:
        cmpq    %rdi, %r8
        ja      .Ldone                  /* lenb > ybytes -> finished    */

        movq    %r8, %r9
        shrq    $1, %r9                 /* halfb = lenb/2               */
        movq    %r10, %r11
        addq    %r11, %r11              /* 2*stepb (twiddle advance)    */
        movq    %rcx, %rax              /* base = y                     */

        .p2align 4
.Lblock:
        movq    %rsi, %r12              /* tp = tw                      */
        movq    %rax, %rbx              /* p  = base                    */
        leaq    (%rax,%r9), %r13        /* inner end = base + halfb     */

        .p2align 4
.Lk:
        /* w = [ tw[k*step] , tw[(k+1)*step] ] */
        vmovupd (%r12), %xmm1
        vinsertf128 $1, (%r12,%r10), %ymm1, %ymm1

        vmovupd (%rbx,%r9), %ymm2       /* v = [v0, v1]                 */

        vmovddup %ymm1, %ymm3           /* [wr0,wr0,wr1,wr1]            */
        vshufpd $15, %ymm1, %ymm1, %ymm4 /* [wi0,wi0,wi1,wi1]           */
        vshufpd $5,  %ymm2, %ymm2, %ymm5 /* [vi0,vr0,vi1,vr1]           */
        vmulpd  %ymm3, %ymm2, %ymm3     /* [vr*wr, vi*wr]               */
        vmulpd  %ymm4, %ymm5, %ymm4     /* [vi*wi, vr*wi]               */
        vaddsubpd %ymm4, %ymm3, %ymm3   /* v*w                          */

        vmovupd (%rbx), %ymm0           /* u                            */
        vaddpd  %ymm3, %ymm0, %ymm6
        vsubpd  %ymm3, %ymm0, %ymm7
        vmovupd %ymm6, (%rbx)
        vmovupd %ymm7, (%rbx,%r9)

        addq    $32, %rbx
        addq    %r11, %r12
        cmpq    %r13, %rbx
        jb      .Lk

        addq    %r8, %rax               /* next block                   */
        cmpq    %rdx, %rax
        jb      .Lblock

        addq    %r8, %r8                /* lenb  *= 2                   */
        shrq    $1, %r10                /* stepb /= 2                   */
        jmp     .Lstage

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
