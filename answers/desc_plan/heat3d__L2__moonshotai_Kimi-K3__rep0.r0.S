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
 *   center [rsi]   k-1 [rsi-8]  k+1 [rsi+8]
 *   j-1 [rsi+r8]   j+1 [rsi+r12]  i-1 [rsi+r9]  i+1 [rsi+r13]
 *   store [rsi+r11] (A->B)  or  [rsi+rcx] (B->A)
 */

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .text

/* ------------------------------------------------------------------ */
/* One half-step over the interior of the source array.  r10 must      */
/* point at source element (1,1,0) on entry; \off is the byte offset   */
/* from source array to destination array (r11 or rcx).                */
/* ------------------------------------------------------------------ */
    .macro HALFSTEP off
    lea     rbx, [r15 + r14*4]      /* i count = n-2 = 4*nv + rem      */
.Lhs_i\@:
    lea     rbp, [r15 + r14*4]      /* j count = n-2                   */
.Lhs_j\@:
    lea     rsi, [r10 + 8]          /* source element (i,j,1)          */

    /* ---- vector part: nv chunks of 4 doubles ---- */
    mov     rax, r14
    test    rax, rax
    jz      .Lhs_tail\@
.Lhs_vec\@:
    vmovupd ymm0, [rsi]             /* center                          */
    vmovupd ymm1, [rsi - 8]         /* k-1                             */
    vmovupd ymm2, [rsi + 8]         /* k+1                             */
    vmovupd ymm3, [rsi + r9]        /* i-1                             */
    vmovupd ymm4, [rsi + r13]       /* i+1                             */
    vmovupd ymm5, [rsi + r8]        /* j-1                             */
    vmovupd ymm6, [rsi + r12]       /* j+1                             */
    vaddpd  ymm7, ymm0, ymm0        /* 2*center                        */
    vaddpd  ymm3, ymm3, ymm4
    vsubpd  ymm3, ymm3, ymm7        /* Di = (i-1)+(i+1) - 2c           */
    vaddpd  ymm5, ymm5, ymm6
    vsubpd  ymm5, ymm5, ymm7        /* Dj                              */
    vaddpd  ymm1, ymm1, ymm2
    vsubpd  ymm1, ymm1, ymm7        /* Dk                              */
    vaddpd  ymm3, ymm3, ymm5
    vaddpd  ymm3, ymm3, ymm1        /* s = Di + Dj + Dk                */
    vmulpd  ymm3, ymm3, ymm15       /* 0.125 * s                       */
    vaddpd  ymm3, ymm3, ymm0        /* center + 0.125 * s              */
    vmovupd [rsi + \off], ymm3      /* store into destination array    */
    add     rsi, 32
    dec     rax
    jnz     .Lhs_vec\@

    /* ---- scalar tail: rem (0..3) elements ---- */
.Lhs_tail\@:
    mov     rax, r15
    test    rax, rax
    jz      .Lhs_row\@
.Lhs_scal\@:
    vmovsd  xmm0, [rsi]
    vmovsd  xmm1, [rsi - 8]
    vmovsd  xmm2, [rsi + 8]
    vmovsd  xmm3, [rsi + r9]
    vmovsd  xmm4, [rsi + r13]
    vmovsd  xmm5, [rsi + r8]
    vmovsd  xmm6, [rsi + r12]
    vaddsd  xmm7, xmm0, xmm0
    vaddsd  xmm3, xmm3, xmm4
    vsubsd  xmm3, xmm3, xmm7
    vaddsd  xmm5, xmm5, xmm6
    vsubsd  xmm5, xmm5, xmm7
    vaddsd  xmm1, xmm1, xmm2
    vsubsd  xmm1, xmm1, xmm7
    vaddsd  xmm3, xmm3, xmm5
    vaddsd  xmm3, xmm3, xmm1
    vmulsd  xmm3, xmm3, xmm15
    vaddsd  xmm3, xmm3, xmm0
    vmovsd  [rsi + \off], xmm3
    add     rsi, 8
    dec     rax
    jnz     .Lhs_scal\@

    /* ---- advance one j row ---- */
.Lhs_row\@:
    add     r10, r12                /* (i,j,0) -> (i,j+1,0)            */
    dec     rbp
    jnz     .Lhs_j\@

    /* ---- advance one i plane: r10 += S2 - (n-2)*S1 ---- */
    add     r10, r13
    lea     rax, [r15 + r14*4]      /* n-2                             */
    imul    rax, r12                /* (n-2)*S1                        */
    sub     r10, rax                /* (i,n-1,0) -> (i+1,1,0)          */
    dec     rbx
    jnz     .Lhs_i\@
    .endm

/* ------------------------------------------------------------------ */
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    /* inter-array byte offsets */
    mov     r11, rcx
    sub     r11, rdx                /* r11 = B - A                     */
    mov     rcx, r11
    neg     rcx                     /* rcx = A - B                     */

    /* strides (rsi = n is fully consumed here) */
    lea     r12, [rsi*8]            /* S1 = 8*n                        */
    mov     r13, r12
    imul    r13, rsi                /* S2 = 8*n*n                      */
    mov     r8, r12
    neg     r8                      /* -S1                             */
    mov     r9, r13
    neg     r9                      /* -S2                             */

    /* interior extent: n-2 = 4*nv + rem   (n >= 3, so n-2 >= 1) */
    mov     rax, rsi
    sub     rax, 2
    mov     r14, rax
    shr     r14, 2                  /* nv                              */
    mov     r15, rax
    and     r15, 3                  /* rem                             */

    vbroadcastsd ymm15, [rip + .LC0] /* 0.125 in all lanes             */

    /* rdi = tsteps >= 1 : do-while step loop */
.Lstep:
    /* half-step 1: source = A, destination = B */
    lea     r10, [rdx + r13]
    add     r10, r12                /* &A(1,1,0)                       */
    HALFSTEP r11

    /* half-step 2: source = B, destination = A */
    lea     r10, [rdx + r11]        /* base of B                       */
    add     r10, r13
    add     r10, r12                /* &B(1,1,0)                       */
    HALFSTEP rcx

    dec     rdi
    jnz     .Lstep

    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size   heat3d, .-heat3d
