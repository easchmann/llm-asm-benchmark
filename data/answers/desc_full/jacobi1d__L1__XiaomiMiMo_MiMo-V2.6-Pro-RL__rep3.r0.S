/*
 *  jacobi1d(tsteps, n, A, B)
 *
 *  repeat tsteps times:
 *      for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *      for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 *  System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *  The inner loops are vectorised with AVX (4 doubles per iteration).
 *  For a vector chunk starting at i the loads read A[i-1 .. i+4]; since a
 *  chunk is only taken while i+3 <= n-2, the highest index read is i+4 <= n-1,
 *  so no element outside [0, n-1] is ever accessed.
 *  The division is done with VDIVSD/VDIVPD so the results are bit-identical
 *  to the C statement (a+b+c)/3.0 (addition order preserved as well).
 *
 *  Only caller-saved registers are used, so nothing needs to be saved.
 */

        .text

        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        test    rdi, rdi
        jle     .Ldone
        cmp     rsi, 3
        jl      .Ldone

        vmovupd ymm15, [rip + .Lthree]      /* ymm15 = 3.0 3.0 3.0 3.0 */
        lea     r11, [rsi - 2]              /* r11 = n-2 = #elements updated */

        .p2align 4
.Ltsteps:
        /* -------- phase 1:  B[i] <- (A[i-1] + A[i] + A[i+1]) / 3 -------- */
        mov     r8, r11                     /* remaining elements          */
        mov     r9, rdx                     /* pA = &A[0]   (reads A[i-1]) */
        lea     r10, [rcx + 8]              /* pB = &B[1]                  */

        cmp     r8, 4
        jb      .Lp1_tail
        .p2align 4
.Lp1_vec:
        vmovupd ymm0, [r9]                  /* A[i-1 .. i+2] */
        vmovupd ymm1, [r9 + 16]             /* A[i   .. i+3] */
        vaddpd  ymm0, ymm0, ymm1
        vmovupd ymm1, [r9 + 32]             /* A[i+1 .. i+4] */
        vaddpd  ymm0, ymm0, ymm1
        vdivpd  ymm0, ymm0, ymm15
        vmovupd [r10], ymm0                 /* B[i .. i+3]   */
        add     r9, 32
        add     r10, 32
        sub     r8, 4
        cmp     r8, 4
        jae     .Lp1_vec

.Lp1_tail:
        test    r8, r8
        jz      .Lphase2
        .p2align 4
.Lp1_sca:
        vmovsd  xmm0, [r9]
        vmovsd  xmm1, [r9 + 8]
        vaddsd  xmm0, xmm0, xmm1
        vmovsd  xmm1, [r9 + 16]
        vaddsd  xmm0, xmm0, xmm1
        vdivsd  xmm0, xmm0, xmm15
        vmovsd  [r10], xmm0
        add     r9, 8
        add     r10, 8
        dec     r8
        jnz     .Lp1_sca

.Lphase2:
        /* -------- phase 2:  A[i] <- (B[i-1] + B[i] + B[i+1]) / 3 -------- */
        mov     r8, r11
        mov     r9, rcx                     /* pB = &B[0]   (reads B[i-1]) */
        lea     r10, [rdx + 8]              /* pA = &A[1]                  */

        cmp     r8, 4
        jb      .Lp2_tail
        .p2align 4
.Lp2_vec:
        vmovupd ymm0, [r9]
        vmovupd ymm1, [r9 + 16]
        vaddpd  ymm0, ymm0, ymm1
        vmovupd ymm1, [r9 + 32]
        vaddpd  ymm0, ymm0, ymm1
        vdivpd  ymm0, ymm0, ymm15
        vmovupd [r10], ymm0                 /* A[i .. i+3] */
        add     r9, 32
        add     r10, 32
        sub     r8, 4
        cmp     r8, 4
        jae     .Lp2_vec

.Lp2_tail:
        test    r8, r8
        jz      .Lstep_done
        .p2align 4
.Lp2_sca:
        vmovsd  xmm0, [r9]
        vmovsd  xmm1, [r9 + 8]
        vaddsd  xmm0, xmm0, xmm1
        vmovsd  xmm1, [r9 + 16]
        vaddsd  xmm0, xmm0, xmm1
        vdivsd  xmm0, xmm0, xmm15
        vmovsd  [r10], xmm0
        add     r9, 8
        add     r10, 8
        dec     r8
        jnz     .Lp2_sca

.Lstep_done:
        dec     rdi
        jnz     .Ltsteps

        vzeroupper
.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d


        .section        .rodata
        .align  32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
