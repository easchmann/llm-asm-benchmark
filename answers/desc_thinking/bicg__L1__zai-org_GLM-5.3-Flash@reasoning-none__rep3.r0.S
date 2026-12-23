# bicg kernel -- x86-64 GNU assembler (AT&T syntax), System V ABI.
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   A : n x m row-major matrix, A[i][j] = A[i*m + j]
#   s, p : m doubles        q, r : n doubles
#
#   s[j] = 0.0                              for j = 0..m-1
#   for i = 0..n-1:
#       q[i] = sum_{j=0..m-1} A[i][j]*p[j]
#       s[j] += r[i]*A[i][j]                for j = 0..m-1
#
# Arguments (System V):
#   m -> %rdi, n -> %rsi, A -> %rdx, s -> %rcx, q -> %r8, p -> %r9,
#   r -> 8(%rsp)  (7th argument, passed on the stack)
#
# Uses AVX (256-bit) SIMD; the register broadcast (vbroadcastsd xmm->ymm)
# is AVX2, which is permitted.  No FMA used, no AVX-512, no function calls.
# The per-element update sequence of s (row i contribution in row order)
# matches the reference exactly; the q dot product is reassociated across
# vector lanes.

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4

    # Register map:
    #   %rbp = m                      %rsi = rows remaining (n)
    #   %rdx = A, current row (advanced by 8*m per row)
    #   %rcx = s                      %r8  = q (advanced by 8 per row)
    #   %r9  = p                      %r10 = r (advanced by 8 per row)
    #   %r11 = m - m%4   (end of full 4-wide blocks)
    #   %rax = m - m%8   (end of full 8-wide blocks)
    #   %rdi = j (column index)
    #   %ymm0/%ymm7 = q dot-product accumulators
    #   %ymm1/%xmm1 = q accumulator for scalar tail
    #   %ymm2 = broadcast of r[i]
    #   %ymm3, %ymm4 = loaded data      %ymm5, %ymm6 = scratch

bicg:
    /* the 7th argument (r) lives at 8(%rsp) on function entry */
    movq    8(%rsp), %r10           /* %r10 = r                      */

    pushq   %rbp                    /* callee-saved register for m   */
    movq    %rdi, %rbp              /* %rbp = m                      */

    movq    %rbp, %r11
    andq    $-4, %r11               /* %r11 = m - (m % 4)            */
    movq    %rbp, %rax
    andq    $-8, %rax               /* %rax = m - (m % 8)            */

    /* ---------------- s[0..m-1] = 0.0 ---------------- */
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %edi, %edi
    cmpq    %r11, %rdi
    jae     .Lzero_scalar
.Lzero_v:
    vmovupd %ymm1, (%rcx,%rdi,8)
    addq    $4, %rdi
    cmpq    %r11, %rdi
    jb      .Lzero_v
.Lzero_scalar:
    cmpq    %rbp, %rdi
    jae     .Lzero_done
.Lzero_s:
    vmovsd  %xmm1, (%rcx,%rdi,8)
    addq    $1, %rdi
    cmpq    %rbp, %rdi
    jb      .Lzero_s
.Lzero_done:

    /* ---------------- main loop over the n rows ---------------- */
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     /* q accumulator (even blocks)   */
    vxorpd  %ymm7, %ymm7, %ymm7     /* q accumulator (odd blocks)    */
    vxorpd  %ymm1, %ymm1, %ymm1     /* q accumulator (scalar tail)   */
    vmovsd  (%r10), %xmm2           /* r[i]                          */
    addq    $8, %r10                /* advance r                     */
    vbroadcastsd %xmm2, %ymm2       /* all four lanes = r[i] (AVX2)  */
    xorl    %edi, %edi              /* j = 0                         */

    cmpq    %rax, %rdi              /* --- 8-wide part ---           */
    jae     .Lvec4
.Lvec8:
    vmovupd (%rdx,%rdi,8), %ymm3    /* A[i][j..j+3]                  */
    vmovupd (%r9,%rdi,8),  %ymm4    /* p[j..j+3]                     */
    vmulpd  %ymm3, %ymm4, %ymm5     /* A[i][j..] * p[j..]            */
    vaddpd  %ymm5, %ymm0, %ymm0     /* qacc += A*p                   */
    vmulpd  %ymm2, %ymm3, %ymm6     /* r[i] * A[i][j..]              */
    vaddpd  (%rcx,%rdi,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rdi,8)    /* s[j..j+3] += r[i]*A[i][j..]   */

    vmovupd 32(%rdx,%rdi,8), %ymm3  /* A[i][j+4..j+7]                */
    vmovupd 32(%r9,%rdi,8),  %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7     /* second accumulator            */
    vmulpd  %ymm2, %ymm3, %ymm6
    vaddpd  32(%rcx,%rdi,8), %ymm6, %ymm6
    vmovupd %ymm6, 32(%rcx,%rdi,8)

    addq    $8, %rdi
    cmpq    %rax, %rdi
    jb      .Lvec8

    /* --- one left-over 4-wide block --- */
.Lvec4:
    cmpq    %r11, %rdi
    jae     .Ltail
.Lvec4b:
    vmovupd (%rdx,%rdi,8), %ymm3
    vmovupd (%r9,%rdi,8),  %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm3, %ymm6
    vaddpd  (%rcx,%rdi,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rdi,8)
    addq    $4, %rdi
    cmpq    %r11, %rdi
    jb      .Lvec4b

    /* --- scalar remainder: j in [m & ~3, m) --- */
.Ltail:
    cmpq    %rbp, %rdi
    jae     .Lqstore
.Ltails:
    vmovsd  (%rdx,%rdi,8), %xmm3    /* a = A[i][j]                   */
    vmovsd  (%r9,%rdi,8),  %xmm4    /* p[j]                          */
    vmulsd  %xmm3, %xmm4, %xmm4     /* a * p[j]                      */
    vaddsd  %xmm4, %xmm1, %xmm1     /* q_tail_acc += a*p[j]          */
    vmulsd  %xmm2, %xmm3, %xmm3     /* a * r[i]                      */
    vaddsd  (%rcx,%rdi,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rdi,8)    /* s[j] += a*r[i]                */
    addq    $1, %rdi
    cmpq    %rbp, %rdi
    jb      .Ltails

.Lqstore:
    /* q[i] = sum of the four lanes of both accumulators + tail */
    vaddpd       %ymm7, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm3   /* upper two lanes               */
    vaddpd       %xmm3, %xmm0, %xmm0 /* [l0+l2, l1+l3]              */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* low 64 bits = lane total    */
    vaddsd       %xmm1, %xmm0, %xmm0 /* + scalar-tail total         */
    vmovsd       %xmm0, (%r8)       /* q[i]                          */
    addq         $8, %r8            /* advance q                     */

    leaq    (%rdx,%rbp,8), %rdx     /* advance to next row of A      */
    subq    $1, %rsi
    jne     .Lrow

    vzeroupper
    popq    %rbp
    ret
.Lend:
    .size   bicg, .Lend - bicg

    /* mark the stack as non-executable */
    .section .note.GNU-stack,"",@progbits
