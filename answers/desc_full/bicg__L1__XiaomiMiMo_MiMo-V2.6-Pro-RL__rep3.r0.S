/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * A is n x m, row-major: A[i][j] == A[i*m + j]
 * s,p : m elements ; q,r : n elements
 *
 * System V AMD64 args:
 *   rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  8(%rsp)=r
 *
 * Only caller-saved registers are used, so nothing needs to be saved.
 * The function is a leaf, so no stack beyond the incoming argument.
 */

        .text
        .p2align 4,,15
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r11          /* r11 -> r[i] (cursor, +8 per row) */

        /* ---------------- s[j] = 0 for j in [0,m) ---------------- */
        leaq    (,%rdi,8), %rax        /* bytes still to clear            */
        xorq    %r10, %r10             /* byte offset from s              */
        vxorpd  %ymm0, %ymm0, %ymm0

.Lzero_vec:
        cmpq    $32, %rax
        jb      .Lzero_sca
        vmovupd %ymm0, (%rcx,%r10)
        addq    $32, %r10
        subq    $32, %rax
        jmp     .Lzero_vec

.Lzero_sca:
        testq   %rax, %rax
        jz      .Lzero_done
        vmovsd  %xmm0, (%rcx,%r10)     /* store 8 zero bytes              */
        addq    $8, %r10
        subq    $8, %rax
        jmp     .Lzero_sca
.Lzero_done:

        testq   %rsi, %rsi
        jz      .Lend

        /* --------------------- rows of A ------------------------------ */
.Lrow:
        vmovsd       (%r11), %xmm5                 /* xmm5 = r[i]        */
        vbroadcastsd (%r11), %ymm4                 /* ymm4 = r[i],r[i],..*/
        addq         $8, %r11

        vxorpd  %ymm3, %ymm3, %ymm3                 /* q accum (vector)   */
        vxorpd  %xmm7, %xmm7, %xmm7                 /* q accum (tail)     */
        xorq    %r10, %r10                          /* byte offset j*8    */
        leaq    (,%rdi,8), %rax                     /* bytes left in row  */

        /* 4 doubles per iteration:  q += a*p ; s += r[i]*a               */
.Lv:
        cmpq    $32, %rax
        jb      .Lt
        vmovupd   (%rdx,%r10), %ymm0                /* a   = A[i][j..]    */
        vmovupd   (%r9,%r10),  %ymm1                /* p   = p[j..]       */
        vmulpd    %ymm1, %ymm0, %ymm1               /* a*p                */
        vaddpd    %ymm3, %ymm1, %ymm3               /* q accum            */
        vmulpd    %ymm4, %ymm0, %ymm0               /* r[i]*a             */
        vmovupd   (%rcx,%r10), %ymm2                /* s   = s[j..]       */
        vaddpd    %ymm2, %ymm0, %ymm2               /* s += r[i]*a        */
        vmovupd   %ymm2, (%rcx,%r10)
        addq      $32, %r10
        subq      $32, %rax
        jmp       .Lv

        /* 0..3 leftover elements, one double at a time                   */
.Lt:
        testq   %rax, %rax
        jz      .Lrowend
        vmovsd    (%rdx,%r10), %xmm0                /* a                  */
        vmulsd    (%r9,%r10), %xmm0, %xmm1          /* a*p                */
        vaddsd    %xmm1, %xmm7, %xmm7               /* q accum            */
        vmulsd    %xmm5, %xmm0, %xmm1               /* r[i]*a             */
        vaddsd    (%rcx,%r10), %xmm1, %xmm1         /* s[j] + r[i]*a      */
        vmovsd    %xmm1, (%rcx,%r10)
        addq      $8, %r10
        subq      $8, %rax
        jmp       .Lt

        /* q[i] = horizontal sum of ymm3 + scalar tail                    */
.Lrowend:
        vextractf128  $1, %ymm3, %xmm0
        vaddpd        %xmm0, %xmm3, %xmm3
        vhaddpd       %xmm3, %xmm3, %xmm3
        vaddsd        %xmm7, %xmm3, %xmm3
        vmovsd        %xmm3, (%r8)
        addq      $8, %r8                           /* next q[i]          */
        leaq      (%rdx,%rdi,8), %rdx               /* next row of A      */
        decq      %rsi
        jnz       .Lrow

.Lend:
        vzeroupper
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
