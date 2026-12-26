# --------------------------------------------------------------------------
# jacobi1d(long tsteps, long n, double *A, double *B)
#
# Per time step (tsteps times):
#   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
# Elements 0 and n-1 of both arrays are left untouched.
#
# The two sweeps are structurally identical, differing only in the roles of
# A and B.  We exploit this by keeping the source array in %rdx and the
# destination array in %rcx and swapping them (xchg) after every sweep, so a
# single loop body serves both sweeps of a time step.
#
# Vector sweep: 4 doubles per iteration with AVX (unaligned loads/stores),
# left-over interior elements handled element-by-element with SSE-style
# 64-bit ops.  Division by exactly 3.0 is used so results match a plain
# C implementation bit-for-bit.
# --------------------------------------------------------------------------
    .section .rodata
    .align 8
.Lc3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */

    vmovsd      .Lc3(%rip), %xmm0        /* xmm0 = 3.0 (scalar divisor)  */
    vbroadcastsd .Lc3(%rip), %ymm4       /* ymm4 = {3.0,3.0,3.0,3.0}     */

    lea         -2(%rsi), %r8            /* r8 = last interior index n-2 */
    lea         -5(%rsi), %r9            /* r9 = last vector start index */
                                         /*      (start+3 <= n-2  <=>    */
                                         /*       start <= n-5)          */
    add         %rdi, %rdi               /* total sweeps = 2 * tsteps    */

.Lphase:
    mov         $1, %rax                 /* i = 1                        */
    lea         8(%rdx), %r10            /* r10 = &src[i]                */
    lea         8(%rcx), %r11            /* r11 = &dst[i]                */

    cmp         $1, %r9                  /* vector loop only if i=1 fits */
    jl          .Lscalar

.Lvec:
    vmovupd     -8(%r10), %ymm1          /* src[i-1 .. i+2]              */
    vmovupd     0(%r10),  %ymm2          /* src[i   .. i+3]              */
    vmovupd     8(%r10),  %ymm3          /* src[i+1 .. i+4]              */
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm3, %ymm1, %ymm1
    vdivpd      %ymm4, %ymm1, %ymm1      /* (src[i-1]+src[i]+src[i+1])/3 */
    vmovupd     %ymm1, (%r11)            /* dst[i .. i+3]                */
    add         $32, %r10
    add         $32, %r11
    add         $4, %rax                 /* i += 4                       */
    cmp         %r9, %rax
    jle         .Lvec                    /* while (i <= n-5)             */

.Lscalar:
    cmp         %r8, %rax
    jg          .Lendphase               /* done if i > n-2              */

.Lsloop:
    vmovsd      -8(%r10), %xmm1          /* src[i-1]                     */
    vmovsd      0(%r10),  %xmm2          /* src[i]                       */
    vmovsd      8(%r10),  %xmm3          /* src[i+1]                     */
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm3, %xmm1, %xmm1
    vdivsd      %xmm0, %xmm1, %xmm1      /* / 3.0                        */
    vmovsd      %xmm1, (%r11)            /* dst[i]                       */
    add         $8, %r10
    add         $8, %r11
    inc         %rax                     /* ++i                          */
    cmp         %r8, %rax
    jle         .Lsloop                  /* while (i <= n-2)             */

.Lendphase:
    xchg        %rdx, %rcx               /* swap source <-> destination  */
    dec         %rdi                     /* one sweep done               */
    jnz         .Lphase

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
