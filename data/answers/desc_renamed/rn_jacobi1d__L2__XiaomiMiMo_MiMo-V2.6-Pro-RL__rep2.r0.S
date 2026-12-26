/*
 * void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 * System V AMD64 ABI:
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Per round:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3   for i = 1 .. len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3   for i = 1 .. len-2
 *
 * w[0], w[len-1], u[0], u[len-1] are never stored to.
 * u and w do not overlap, so each half-sweep may be produced from
 * the (unchanged during that half-sweep) other array.
 */

        .text
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        movq    %rdi, %r9              /* r9  = w                    */
        movq    %rsi, %r10             /* r10 = reps                 */
        movq    %rdx, %r8              /* r8  = u                    */
        /* rcx = len (kept for the whole run) */

        /* ymm4 = (3.0, 3.0, 3.0, 3.0) -- divide, do not multiply by 1/3 */
        vbroadcastsd .LC3(%rip), %ymm4

.Lrep:
        /* ---------------- sweep 1: w[i] <- avg of u ---------------- */
        movq    %rcx, %r11
        subq    $2, %r11               /* r11 = len-2 = # of elements to write */
        leaq    8(%r9), %rdi           /* dest = &w[1]               */
        leaq    8(%r8), %rsi           /* src  = &u[1]               */

        .p2align 4
.Lvec1:
        cmpq    $4, %r11
        jb      .Lsc_check1
        /* ymm0 = u[i-1..i+2], ymm1 = u[i..i+3], ymm2 = u[i+1..i+4]   */
        vmovupd -8(%rsi), %ymm0
        vmovupd (%rsi),   %ymm1
        vmovupd 8(%rsi),  %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0    /* (u[j-1]+u[j]) for j = i..i+3 */
        vaddpd  %ymm2, %ymm0, %ymm0    /* + u[j+1]                     */
        vdivpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)          /* w[i..i+3]                    */
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %r11
        jmp     .Lvec1

.Lsc_check1:
        testq   %r11, %r11
        jz      .Lsweep2
.Lsc1:
        vmovsd  -8(%rsi), %xmm0
        vaddsd  (%rsi),  %xmm0, %xmm0
        vaddsd  8(%rsi), %xmm0, %xmm0
        vdivsd  %xmm4,   %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r11
        jnz     .Lsc1

        /* ---------------- sweep 2: u[i] <- avg of w ---------------- */
.Lsweep2:
        movq    %rcx, %r11
        subq    $2, %r11
        leaq    8(%r8), %rdi           /* dest = &u[1]               */
        leaq    8(%r9), %rsi           /* src  = &w[1]               */

        .p2align 4
.Lvec2:
        cmpq    $4, %r11
        jb      .Lsc_check2
        vmovupd -8(%rsi), %ymm0
        vmovupd (%rsi),   %ymm1
        vmovupd 8(%rsi),  %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)          /* u[i..i+3]                    */
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %r11
        jmp     .Lvec2

.Lsc_check2:
        testq   %r11, %r11
        jz      .Lrep_end
.Lsc2:
        vmovsd  -8(%rsi), %xmm0
        vaddsd  (%rsi),  %xmm0, %xmm0
        vaddsd  8(%rsi), %xmm0, %xmm0
        vdivsd  %xmm4,   %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r11
        jnz     .Lsc2

.Lrep_end:
        decq    %r10
        jnz     .Lrep

        vzeroupper
        ret
        .size   avg3_sweeps, .-avg3_sweeps

        .section .rodata
        .align  32
.LC3:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
