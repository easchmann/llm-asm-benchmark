/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU as, AT&T syntax, x86-64 System V. AVX1 only.
 *
 * Register map during the computation:
 *   RBX : remaining timesteps
 *   RBP : row-loop counter (rows i = 1 .. n-2)
 *   R12 : n
 *   R13 : current source array base (A or B)
 *   R14 : current destination array base (B or A)
 *   R15 : rowbytes = 8*n (row stride in bytes)
 *   RDX : g = (n-2) >> 2   (number of full 4-lane groups per row; stable)
 *   RSI : t = (n-2) & 3    (tail lanes 0..3; stable)
 *   RAX : inner-loop group counter
 *   RCX : &src[(i-1)*n]    (running "row above" row base)
 *   RDI : &dst[i*n]        (running destination row base)
 *   R8-R11 : per-group running pointers (above, center, below, dst rows)
 *
 * Vector registers:
 *   YMM5 : broadcast 0.2
 *   YMM6 : lane indices {0.0,1.0,2.0,3.0} (used for mask build)
 *   YMM7 : store mask for the masked tail (lane k set iff k < t)
 *   YMM0-4 : stencil loads / accumulator
 *
 * Each timestep is two identical phases: src=A/dst=B, then src=B/dst=A.
 * Since ALL of dst is computed from src before src is modified, and
 * borders of both arrays are never written, the two half-steps implement
 * the required double-buffered Jacobi sweep exactly.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/* PHASE: one full half-step (src = R13, dst = R14).
   Preserves RDX (g), RSI (t), R12, R13, R14, R15, RBX, YMM5, YMM7. */
.macro PHASE
    lea     -2(%r12), %rbp              /* row count m = n-2 */
    mov     %r13, %rcx                  /* src row (i-1) base, starts at row 0 */
    lea     (%r14,%r15), %rdi           /* dst row i base, starts at row 1 */
.Lrow\@:
    lea     8(%rcx), %r10               /* above:  &src[(i-1)*n + 1] */
    lea     8(%rcx,%r15), %r11          /* center: &src[i*n + 1]     */
    lea     8(%rcx,%r15,2), %r8         /* below:  &src[(i+1)*n + 1] */
    lea     8(%rdi), %r9                /* dst:    &dst[i*n + 1]     */

    /* ---- full 4-lane groups ---- */
    mov     %rdx, %rax                  /* g groups */
    test    %rax, %rax
    je      9f
.Linner\@:
    vmovupd (%r11), %ymm0               /* center        A[i][j   .. j+3] */
    vmovupd -8(%r11), %ymm1             /* left stencil  A[i][j-1 .. j+2] */
    vmovupd 8(%r11), %ymm2              /* right stencil A[i][j+1 .. j+4] */
    vmovupd (%r10), %ymm3               /* above         A[i-1][j .. j+3] */
    vmovupd (%r8), %ymm4                /* below         A[i+1][j .. j+3] */
    /* sum in reference order: c + l + r + below + above, left-associated */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %r8
    addq    $32, %r9
    dec     %rax
    jnz     .Linner\@
9:
    /* ---- masked tail (t = 1..3 lanes), skipped when t == 0 ---- */
    test    %rsi, %rsi
    je      8f
    vmovupd (%r11), %ymm0
    vmovupd -8(%r11), %ymm1
    vmovupd 8(%r11), %ymm2
    vmovupd (%r10), %ymm3
    vmovupd (%r8), %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm7, (%r9)      /* only lanes 0..t-1 are written */
8:
    add     %r15, %rcx                  /* advance row bases */
    add     %r15, %rdi
    dec     %rbp
    jnz     .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r12                  /* n */
    mov     %rdi, %rbx                  /* tsteps */
    mov     %rdx, %r13                  /* A */
    mov     %rcx, %r14                  /* B */

    mov     %r12, %r15
    shl     $3, %r15                    /* rowbytes = 8*n */

    /* m = n-2 ; g = m >> 2 ; t = m & 3 */
    mov     %r12, %rax
    sub     $2, %rax                    /* m */
    mov     %rax, %rdx
    shr     $2, %rdx                    /* g */
    and     $3, %rax                    /* t */
    mov     %rax, %rsi                  /* keep t in RSI (stable) */

    /* YMM5 = 0.2 broadcast to all lanes */
    vmovddup .Lc02(%rip), %ymm5

    /* YMM6 = lane indices {0.0, 1.0, 2.0, 3.0} */
    vmovupd .Lidx(%rip), %ymm6

    /* YMM7 = mask, lane k set iff k < t (built with AVX1 only:
       convert t to double, broadcast, compare idx < t). */
    vcvtsi2sdq %rax, %xmm0, %xmm0       /* (double) t */
    vbroadcastsd %xmm0, %ymm1
    vcmppd  $1, %ymm1, %ymm6, %ymm7     /* ymm7[k] = (idx[k] < t) ? -1 : 0 */

.Lts:
    PHASE                               /* src = A, dst = B */
    xchg    %r13, %r14
    PHASE                               /* src = B, dst = A */
    xchg    %r13, %r14
    dec     %rbx
    jnz     .Lts

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 32
.Lidx:
    /* IEEE-754 doubles {0.0, 1.0, 2.0, 3.0} */
    .quad   0x0000000000000000          /* 0.0 */
    .quad   0x3FF0000000000000          /* 1.0 */
    .quad   0x4000000000000000          /* 2.0 */
    .quad   0x4008000000000000          /* 3.0 */
    .align 8
.Lc02:
    .quad   0x3FC999999999999A          /* double 0.2 */
