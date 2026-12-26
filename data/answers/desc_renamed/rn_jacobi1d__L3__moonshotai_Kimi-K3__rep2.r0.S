/* avg3_sweeps(double *w, long reps, double *u, long len)
 *
 * rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Each repetition:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3   for i = 1 .. len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3   for i = 1 .. len-2
 * Boundary elements (0 and len-1) are never written.
 */

    .text
    .globl  avg3_sweeps
    .type   avg3_sweeps, @function
avg3_sweeps:
    mov     %rcx, %r8
    sub     $2, %r8                 /* r8 = interior count n = len - 2 */
    vbroadcastsd .Lc3(%rip), %ymm7  /* ymm7 = {3.0, 3.0, 3.0, 3.0} */

.Lrep:
    /* ---- sweep 1: w[i] = (u[i-1] + u[i] + u[i+1]) / 3 ---- */
    mov     $8, %r9d                /* r9 = byte offset of middle element (i = 1) */
    mov     %r8, %r10
    shr     $2, %r10                /* number of full 4-wide vectors */
    je      1f
0:
    vmovupd -8(%rdx,%r9), %ymm0     /* u[i-1 .. i+2] */
    vmovupd  (%rdx,%r9), %ymm1      /* u[i   .. i+3] */
    vmovupd  8(%rdx,%r9), %ymm2     /* u[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r9)       /* w[i .. i+3] */
    add     $32, %r9
    dec     %r10
    jne     0b
1:
    mov     %r8, %r10
    and     $3, %r10                /* scalar remainder: n & 3 elements */
    je      2f
3:
    vmovsd  -8(%rdx,%r9), %xmm0
    vaddsd  (%rdx,%r9), %xmm0, %xmm0
    vaddsd  8(%rdx,%r9), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%r9)
    add     $8, %r9
    dec     %r10
    jne     3b
2:
    /* ---- sweep 2: u[i] = (w[i-1] + w[i] + w[i+1]) / 3 ---- */
    mov     $8, %r9d
    mov     %r8, %r10
    shr     $2, %r10
    je      1f
0:
    vmovupd -8(%rdi,%r9), %ymm0     /* w[i-1 .. i+2] */
    vmovupd  (%rdi,%r9), %ymm1      /* w[i   .. i+3] */
    vmovupd  8(%rdi,%r9), %ymm2     /* w[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9)       /* u[i .. i+3] */
    add     $32, %r9
    dec     %r10
    jne     0b
1:
    mov     %r8, %r10
    and     $3, %r10
    je      2f
3:
    vmovsd  -8(%rdi,%r9), %xmm0
    vaddsd  (%rdi,%r9), %xmm0, %xmm0
    vaddsd  8(%rdi,%r9), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r9)
    add     $8, %r9
    dec     %r10
    jne     3b
2:
    dec     %rsi                    /* --reps */
    jne     .Lrep

    vzeroupper
    ret
    .size   avg3_sweeps, .-avg3_sweeps

    .section .rodata
    .align  8
.Lc3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
