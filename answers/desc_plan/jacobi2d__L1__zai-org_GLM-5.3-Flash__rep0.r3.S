/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU as, AT&T syntax, x86-64 System V. AVX1 only.
 *
 * Register map:
 *   RBX : remaining timesteps
 *   RBP : row-loop counter (rows i = 1 .. n-2)
 *   R12 : n
 *   R13 : current source array base
 *   R14 : current destination array base
 *   R15 : rowbytes = 8*n
 *   RDX : g = (n-2) >> 2   (full 4-lane groups per row; stable)
 *   RSI : t = (n-2) & 3    (tail columns 0..3; stable)
 *   RAX : inner-loop group counter / tail column counter
 *   RCX : &src[(i-1)*n]    (running "row above" base)
 *   RDI : &dst[i*n]        (running destination row base)
 *   R8-R11 : per-group running pointers (below, dst, above, center rows)
 *
 * Vector registers:
 *   YMM5 : {0.2,0.2,0.2,0.2}  (loaded aligned, all 4 lanes valid)
 *   YMM0-4 : stencil loads / accumulator
 *
 * Each timestep is two identical phases: src=A/dst=B, then src=B/dst=A.
 * All of dst is computed from src before src is modified, and borders of
 * both arrays are never written, so the double-buffered Jacobi sweep is
 * implemented exactly.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

/* PHASE: one full half-step (src = R13, dst = R14).
   Preserves RDX (g), RSI (t), R12, R13, R14, R15, RBX, YMM5. */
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
    /* sum: c + l + r + below + above, left-associated */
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
    /* ---- scalar tail: t remaining columns (t in RSI; skipped if 0).
       All loads stay inside the row: center j = 1+4g .. n-2, so the
       neighbors j-1 and j+1 are <= n-2 / <= n-1 and the above/below rows
       are within rows 0..n-1.  No out-of-bounds reads, no masks. */
    mov     %rsi, %rax
    test    %rax, %rax
    je      8f
.Ltail\@:
    movsd   (%r11), %xmm0               /* A[i][j]      */
    addsd   -8(%r11), %xmm0             /* + A[i][j-1]  */
    addsd   8(%r11), %xmm0              /* + A[i][j+1]  */
    addsd   (%r8), %xmm0                /* + A[i+1][j]  */
    addsd   (%r10), %xmm0               /* + A[i-1][j]  */
    mulsd   %xmm5, %xmm0                /* * 0.2        */
    movsd   %xmm0, (%r9)
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %r8
    addq    $8, %r9
    dec     %rax
    jnz     .Ltail\@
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

    /* YMM5 = {0.2,0.2,0.2,0.2}, loaded from an aligned 32-byte constant
       so every lane is guaranteed correct. */
    vmovapd .Lc02(%rip), %ymm5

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

    /* .size must appear while '.' is still in .text, so that
       '.-jacobi2d' is a constant same-section difference. */
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 32
.Lc02:
    .quad   0x3FC999999999999A          /* double 0.2, four lanes */
    .quad   0x3FC999999999999A
    .quad   0x3FC999999999999A
    .quad   0x3FC999999999999A
