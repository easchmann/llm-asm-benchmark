/* heat3d.S --- explicit 3D heat-equation stencil.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Arrays are n x n x n, last index fastest: (i,j,k) at ((i*n)+j)*n+k.
 * Each of the tsteps iterations performs two half-steps:
 *   B = A + 0.125*(Di A + Dj A + Dk A)     (A -> B)
 *   A = B + 0.125*(Di B + Dj B + Dk B)     (B -> A)
 * Only interior elements 1 <= i,j,k <= n-2 are ever written; boundary
 * elements of both arrays are read-only (and keep their initial values).
 *
 * Register roles after setup:
 *   rdi  remaining steps (counted down)
 *   rdx  base of A (never modified)
 *   r11  DBA = B - A          (byte offset; store index when src = A)
 *   rcx  -DBA = A - B         (store index when src = B)
 *   r12  S1  = 8*n            (j-row stride)
 *   r13  S2  = 8*n*n          (i-plane stride)
 *   r8   -S1
 *   r9   -S2
 *   r14  nv  = (n-2) >> 2     (full 4-wide vectors per row)
 *   r15  rem = (n-2) & 3      (scalar tail per row)
 *   rbx  i counter (n-2 down to 1)
 *   rbp  j counter (n-2 down to 1, reloaded per plane)
 *   rsi  k cursor (pointer to current source element)
 *   r10  row base pointer into source array, element (i, j, 0)
 *   rax  inner-loop counter / scratch
 *   ymm15  0.125 in all four lanes
 *
 * The whole interior is addressable from the k cursor rsi with
 * base+index(+/-8) forms, so no n-dependent 32-bit displacement is
 * ever encoded and any n works:
 *   center (%rsi)   k-1 -8(%rsi)  k+1 8(%rsi)
 *   j-1 (%rsi,%r8)  j+1 (%rsi,%r12)
 *   i-1 (%rsi,%r9)  i+1 (%rsi,%r13)
 *   store (%rsi,%r11) (A->B)  or  (%rsi,%rcx) (B->A)
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .text

/* ------------------------------------------------------------------ */
/* One half-step over the interior of the source array.  r10 must      */
/* point at source element (1,1,0) on entry; \off is the store index   */
/* register holding the byte offset from source to destination array   */
/* (passed as %r11 or %rcx).                                           */
/* ------------------------------------------------------------------ */
    .macro HALFSTEP off
    leaq    (%r15,%r14,4), %rbx     /* i count = n-2 = 4*nv + rem      */
.Lhs_i\@:
    leaq    (%r15,%r14,4), %rbp     /* j count = n-2                   */
.Lhs_j\@:
    leaq    8(%r10), %rsi           /* source element (i,j,1)          */

    /* ---- vector part: nv chunks of 4 doubles ---- */
    movq    %r14, %rax
    testq   %rax, %rax
    jz      .Lhs_tail\@
.Lhs_vec\@:
    vmovupd (%rsi), %ymm0           /* center                          */
    vmovupd -8(%rsi), %ymm1         /* k-1                             */
    vmovupd 8(%rsi), %ymm2          /* k+1                             */
    vmovupd (%rsi,%r9), %ymm3       /* i-1                             */
    vmovupd (%rsi,%r13), %ymm4      /* i+1                             */
    vmovupd (%rsi,%r8), %ymm5       /* j-1                             */
    vmovupd (%rsi,%r12), %ymm6      /* j+1                             */
    vaddpd  %ymm0, %ymm0, %ymm7     /* 2*center                        */
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm7, %ymm3, %ymm3     /* Di = (i-1)+(i+1) - 2c           */
    vaddpd  %ymm6, %ymm5, %ymm5
    vsubpd  %ymm7, %ymm5, %ymm5     /* Dj                              */
    vaddpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm7, %ymm1, %ymm1     /* Dk                              */
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3     /* s = Di + Dj + Dk                */
    vmulpd  %ymm15, %ymm3, %ymm3    /* 0.125 * s                       */
    vaddpd  %ymm0, %ymm3, %ymm3     /* center + 0.125 * s              */
    vmovupd %ymm3, (%rsi,\off)      /* store into destination array    */
    addq    $32, %rsi
    decq    %rax
    jnz     .Lhs_vec\@

    /* ---- scalar tail: rem (0..3) elements ---- */
.Lhs_tail\@:
    movq    %r15, %rax
    testq   %rax, %rax
    jz      .Lhs_row\@
.Lhs_scal\@:
    vmovsd  (%rsi), %xmm0
    vmovsd  -8(%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  (%rsi,%r9), %xmm3
    vmovsd  (%rsi,%r13), %xmm4
    vmovsd  (%rsi,%r8), %xmm5
    vmovsd  (%rsi,%r12), %xmm6
    vaddsd  %xmm0, %xmm0, %xmm7
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,\off)
    addq    $8, %rsi
    decq    %rax
    jnz     .Lhs_scal\@

    /* ---- advance one j row ---- */
.Lhs_row\@:
    addq    %r12, %r10              /* (i,j,0) -> (i,j+1,0)            */
    decq    %rbp
    jnz     .Lhs_j\@

    /* ---- advance one i plane: r10 += S2 - (n-2)*S1 ---- */
    addq    %r13, %r10
    leaq    (%r15,%r14,4), %rax     /* n-2                             */
    imulq   %r12, %rax              /* (n-2)*S1                        */
    subq    %rax, %r10              /* (i,n-1,0) -> (i+1,1,0)          */
    decq    %rbx
    jnz     .Lhs_i\@
    .endm

/* ------------------------------------------------------------------ */
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* inter-array byte offsets */
    movq    %rcx, %r11
    subq    %rdx, %r11              /* r11 = B - A                     */
    movq    %r11, %rcx
    negq    %rcx                    /* rcx = A - B                     */

    /* strides (rsi = n is fully consumed here) */
    movq    %rsi, %r12
    shlq    $3, %r12                /* S1 = 8*n                        */
    movq    %r12, %r13
    imulq   %rsi, %r13              /* S2 = 8*n*n                      */
    movq    %r12, %r8
    negq    %r8                     /* -S1                             */
    movq    %r13, %r9
    negq    %r9                     /* -S2                             */

    /* interior extent: n-2 = 4*nv + rem   (n >= 3, so n-2 >= 1) */
    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, %r14
    shrq    $2, %r14                /* nv                              */
    movq    %rax, %r15
    andq    $3, %r15                /* rem                             */

    vbroadcastsd .LC0(%rip), %ymm15 /* 0.125 in all lanes              */

    /* rdi = tsteps >= 1 : do-while step loop */
.Lstep:
    /* half-step 1: source = A, destination = B */
    leaq    (%rdx,%r13), %r10
    addq    %r12, %r10              /* &A(1,1,0)                       */
    HALFSTEP %r11

    /* half-step 2: source = B, destination = A */
    leaq    (%rdx,%r11), %r10       /* base of B                       */
    addq    %r13, %r10
    addq    %r12, %r10              /* &B(1,1,0)                       */
    HALFSTEP %rcx

    decq    %rdi
    jnz     .Lstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d
