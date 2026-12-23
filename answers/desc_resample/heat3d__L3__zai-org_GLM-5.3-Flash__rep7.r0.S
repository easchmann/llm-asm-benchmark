/* heat3d.s — GNU assembler, AT&T syntax, x86-64 System V
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *   element (i,j,k) is at index (i*n + j)*n + k
 *
 * Repeats tsteps times:
 *   B[i][j][k] = A[i][j][k] + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                            + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                            + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *   then the same from B back into A.  Boundary values of both arrays are
 *   never written, so they stay fixed.
 *
 * Vectorized along k (contiguous, last index) with 4-wide (YMM) AVX ops and
 * a scalar tail; n is a runtime argument.  Uses only AVX (no AVX-512).
 */

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function

/*
 * ST dst, src
 *
 * For every interior point: dst = src + 0.125*second differences of src.
 * Only interior elements of dst are touched (boundaries of dst are left
 * as they are, which is exactly what the algorithm requires).
 *
 * Register usage inside the macro:
 *   %rbx : src cursor (current center element on the src side)
 *   %rbp : dst cursor (same position on the dst side)
 *   %r8  : i-slab counter (m = n-2 slabs)
 *   %r9  : j-row counter within a slab (m rows)
 *   %rax : k loop counter
 *   %r11 : row stride in bytes      (n*8)
 *   %r12 : slab stride in bytes     (n*n*8)
 *   %r15 : -row stride              (j-1 neighbour)
 *   %r10 : -slab stride             (i-1 neighbour)
 *   %r13 : vector iteration count per row ((n-2) & ~3)
 *   %r14 : scalar tail count per row ((n-2) & 3)
 *   %ymm8: 2.0 broadcast, %ymm9: 0.125 broadcast (set up by caller)
 * Clobbers: rax, rbx, rbp, r8-r15, xmm0-2, xmm7 (all caller-saved or saved).
 * Does not touch rdi (tsteps), rsi (n), rcx/rdx (array pointers).
 */
.macro ST dst, src
    movq    %rsi, %rax
    subq    $2, %rax                /* m = n-2 */
    movq    %rax, %r8
    imulq   %rax, %r8               /* number of (i,j) rows = m*m */
    movq    %rax, %r13
    andq    $-4, %r13               /* vector iterations per row */
    movq    %rax, %r14
    andq    $3, %r14                /* scalar tail per row */
    movq    %rsi, %r11
    shlq    $3, %r11                /* row stride = n*8 */
    movq    %rsi, %r12
    imulq   %r11, %r12              /* slab stride = n*n*8 */
    movq    %r11, %r15
    negq    %r15                    /* -row stride */
    movq    %r12, %r10
    negq    %r10                    /* -slab stride */

    /* cursor -> element (i=1, j=1, k=1):
       offset = src + 1*rx + 1*ry + 1*8 */
    movq    \src, %rbx
    addq    %r12, %rbx
    addq    %r11, %rbx
    addq    $8, %rbx
    movq    \dst, %rbp
    addq    %r12, %rbp
    addq    %r11, %rbp
    addq    $8, %rbp

.Lband_\@:                          /* loop over i = 1 .. n-2 */
    movq    %rsi, %r9
    subq    $2, %r9                 /* j loop count = m */
.Lrow_\@:                           /* loop over j = 1 .. n-2 */

    /* ---- vector part: 4 k-values per iteration ---- */
    movq    %r13, %rax
    testq   %rax, %rax
    je      .Ltail_\@
.Lvec_\@:
    /* i axis: (i+1) - 2.0 + (i-1) */
    vmovupd (%rbx,%r12), %ymm1      /* A[i+1][j][k..k+3] */
    vsubpd  %ymm8, %ymm1, %ymm1
    vmovupd (%rbx,%r10), %ymm7      /* A[i-1][j][k..k+3] */
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1     /* t_i = 0.125*(...) */
    vmovupd (%rbx), %ymm0           /* A[i][j][k..k+3] */
    vaddpd  %ymm1, %ymm0, %ymm7     /* A + t_i */
    /* j axis */
    vmovupd (%rbx,%r11), %ymm1      /* A[i][j+1][k..k+3] */
    vsubpd  %ymm8, %ymm1, %ymm1
    vmovupd (%rbx,%r15), %ymm2      /* A[i][j-1][k..k+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7     /* + t_j */
    /* k axis */
    vmovupd 8(%rbx), %ymm1          /* A[i][j][k+1..k+4] */
    vsubpd  %ymm8, %ymm1, %ymm1
    vmovupd -8(%rbx), %ymm2         /* A[i][j][k-1..k+2] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7     /* + t_k */
    vmovupd %ymm7, (%rbp)           /* dst[i][j][k..k+3] */
    addq    $32, %rbx
    addq    $32, %rbp
    decq    %rax
    jnz     .Lvec_\@

.Ltail_\@:
    /* ---- scalar part: remaining (n-2) & 3 k-values ---- */
    movq    %r14, %rax
    testq   %rax, %rax
    je      .Lrowend_\@
.Lscl_\@:
    vmovsd  (%rbx,%r12), %xmm1
    vsubsd  %xmm8, %xmm1, %xmm1
    vmovsd  (%rbx,%r10), %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmovsd  (%rbx), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm7
    vmovsd  (%rbx,%r11), %xmm1
    vsubsd  %xmm8, %xmm1, %xmm1
    vmovsd  (%rbx,%r15), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  8(%rbx), %xmm1
    vsubsd  %xmm8, %xmm1, %xmm1
    vmovsd  -8(%rbx), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    vmovsd  %xmm7, (%rbp)
    addq    $8, %rbx
    addq    $8, %rbp
    decq    %rax
    jnz     .Lscl_\@

.Lrowend_\@:
    /* after the full k range the cursor sits at rowbase + ry - 8;
       +16 lands exactly on the first center of the next row */
    addq    $16, %rbx
    addq    $16, %rbp
    decq    %r9
    jnz     .Lrow_\@

    /* crossing to the next i-slab skips 2 additional rows (j = n-1, j = n
       of the previous band are boundary rows): rowbase(i+1,1)
       = rowbase(i,n-2) + 3*ry, and we are already at rowbase + ry */
    leaq    (%r11,%r11), %rax       /* 2*row stride */
    addq    %rax, %rbx
    addq    %rax, %rbp
    decq    %r8
    jnz     .Lband_\@
.endm

    .p2align 4
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovupd .LC0(%rip), %ymm8       /* broadcast 2.0   */
    vmovupd .LC1(%rip), %ymm9       /* broadcast 0.125 */

.Lstep:
    ST      %rcx, %rdx              /* B[interior] = stencil(A) */
    ST      %rdx, %rcx              /* A[interior] = stencil(B) */
    decq    %rdi
    jnz     .Lstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.Lend_heat3d:
    .size   heat3d, .Lend_heat3d-heat3d

    .section .rodata.cst32, "aM", @progbits, 32
    .align  32
.LC0:
    .double 2.0, 2.0, 2.0, 2.0
.LC1:
    .double 0.125, 0.125, 0.125, 0.125
    .text
