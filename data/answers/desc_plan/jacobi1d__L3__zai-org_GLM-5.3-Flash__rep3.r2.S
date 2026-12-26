/* jacobi1d - Jacobi 1-D stencil, GNU as, AT&T syntax, System V x86-64
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For each time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3)   for i = 1..n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3)   for i = 1..n-2
 * Elements 0 and n-1 of both arrays are never written.
 *
 * Vector loop: AVX (256-bit), tail: SSE2.  No AVX-512, no calls.
 *
 * Fix vs. previous attempt: the 1/3 constant is now materialized in a
 * register (movabs + vmovq + vpbroadcastq) instead of a wide memory
 * broadcast from an 8-byte .rodata object, which read 24 bytes of
 * adjacent garbage as the "constant" and produced NaNs / wrong factors.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/* ---- pass-body macro: one full interior pass -----------------------
 *   %rdx = source base, %rcx = destination base, %rsi = n
 *   %rax = source running pointer
 *   %r8  = destination running pointer (starts at dst + 8)
 *   %r10 = number of 4-element vector groups
 *   %r11 = leftover scalar elements
 *   %ymm0 = 1/3 broadcast in all four 64-bit lanes,
 *   %xmm1 = 1/3 scalar copy for the SSE tail
 */
    .macro  PASS_BODY
        mov     %rdx, %rax              /* source running pointer        */
        lea     8(%rcx), %r8            /* first store target: dst[1]    */
        lea     -2(%rsi), %r10          /* m = n - 2  (interior count)   */
        mov     %r10, %r11
        and     $-4, %r10               /* full = m & ~3                 */
        shr     $2, %r10                /* vcnt = number of vector groups*/
        and     $3, %r11                /* tail = m & 3                  */
        test    %r10, %r10
        jz      .Lskipv\@               /* guard the do-while vector loop */
    .Lvec\@:
        vmovupd (%rax), %ymm2           /* S[4k .. 4k+3]                 */
        vmovupd 8(%rax), %ymm3          /* S[4k+1 .. 4k+4]               */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 16(%rax), %ymm4         /* S[4k+2 .. 4k+5]               */
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2     /* * (1/3) in all four lanes     */
        vmovupd %ymm2, (%r8)            /* D[4k+1 .. 4k+4]               */
        add     $32, %rax
        add     $32, %r8
        dec     %r10
        jnz     .Lvec\@
    .Lskipv\@:
        test    %r11, %r11
        jz      .Lskips\@               /* scalar tail may be empty      */
    .Lsca\@:
        movsd   (%rax), %xmm2           /* S[i-1]                        */
        addsd   8(%rax), %xmm2          /* S[i]                          */
        addsd   16(%rax), %xmm2         /* S[i+1]                        */
        mulsd   %xmm1, %xmm2            /* * (1/3)                       */
        movsd   %xmm2, (%r8)            /* D[i]                          */
        add     $8, %rax
        add     $8, %r8
        dec     %r11
        jnz     .Lsca\@
    .Lskips\@:
    .endm

    .text
jacobi1d:
    /* Build the 1/3 constant (0x3FD5555555555555) entirely in registers:
     * %ymm0 = 1/3 replicated in all four 64-bit lanes,
     * %xmm1 = same value as a scalar copy for the SSE tail loop.
     */
    movabs  $0x3FD5555555555555, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0           /* AVX2: broadcast qword to ymm  */
    movapd  %xmm0, %xmm1                /* low xmm lanes already hold 1/3 */

    /* register map:
     *   %rdi : time-step counter
     *   %rsi : n, kept unmodified for the whole function
     *   %rdx / %rcx : source / destination base for the current pass
     *   %rax, %r8, %r10, %r11, %ymm2-%ymm4 : per-pass temporaries
     */
.Ltime:
    PASS_BODY                           /* pass 1: A -> B  (%rdx = A, %rcx = B) */
    xchg    %rdx, %rcx                  /* swap roles                    */
    PASS_BODY                           /* pass 2: B -> A  (reads B, writes A)  */
    xchg    %rdx, %rcx                  /* restore %rdx = A, %rcx = B    */
    dec     %rdi
    jnz     .Ltime                      /* do-while: executes at least once */

    vzeroupper                          /* clear upper YMM state         */
    ret

    .size   jacobi1d, .-jacobi1d
