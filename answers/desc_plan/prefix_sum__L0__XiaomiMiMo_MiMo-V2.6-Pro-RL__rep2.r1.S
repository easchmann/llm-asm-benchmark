/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * x86-64 System V (Linux), GNU as, AT&T syntax.
 *
 * BASELINE SSE2 ONLY — no AVX/AVX2/AVX-512 opcode is emitted (that would
 * SIGILL wherever VEX.256/AVX2 is unavailable), so the code is legal on
 * every x86-64 processor.  SSE2 is mandatory in 64-bit mode.
 *
 * Algorithm (identical to the original plan, width reduced 4 -> 2 lanes):
 *   - inclusive scan of 2 longs inside an XMM register via one
 *     zero-filled 8-byte lane shift (Hillis-Steele step),
 *   - add a broadcast of the scalar carry s,
 *   - store the two outputs, s = lane 1 of the result.
 *
 * Phases: 8 elements/iteration (unrolled x4), then 2 elements/iteration,
 * then a scalar tail of at most 1 element.  Unaligned movdqu everywhere,
 * no stack usage, no calls, no callee-saved registers touched.
 */

        .text

        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        xorl    %r9d, %r9d                  /* s = 0                         */
        movq    %r9, %xmm1                  /* xmm1 = [0, 0]                 */
        punpcklqdq %xmm1, %xmm1             /* xmm1 = [s, s] carry broadcast */
        /* rdi = remaining count, rsi = next a element, rdx = next out slot   */

        cmpq    $8, %rdi
        jb      .Lafter8

        .p2align 4
.Lloop8:
        /* ---- pair 0: a[i], a[i+1] ---- */
        movdqu  0x00(%rsi), %xmm2           /* v = [a0, a1]                  */
        movdqa  %xmm2, %xmm3                /*                               */
        pslldq  $8, %xmm3                   /* shift 1 lane: [0 , a0]        */
        paddq   %xmm3, %xmm2                /* block prefix [a0, a0+a1]      */
        paddq   %xmm1, %xmm2                /* + carry, both lanes           */
        movdqu  %xmm2, 0x00(%rdx)           /* out[i], out[i+1]              */
        pshufd  $0xEE, %xmm2, %xmm1         /* carry = lane 1, duplicated    */

        /* ---- pair 1: a[i+2], a[i+3] ---- */
        movdqu  0x10(%rsi), %xmm2
        movdqa  %xmm2, %xmm3
        pslldq  $8, %xmm3
        paddq   %xmm3, %xmm2
        paddq   %xmm1, %xmm2
        movdqu  %xmm2, 0x10(%rdx)
        pshufd  $0xEE, %xmm2, %xmm1

        /* ---- pair 2: a[i+4], a[i+5] ---- */
        movdqu  0x20(%rsi), %xmm2
        movdqa  %xmm2, %xmm3
        pslldq  $8, %xmm3
        paddq   %xmm3, %xmm2
        paddq   %xmm1, %xmm2
        movdqu  %xmm2, 0x20(%rdx)
        pshufd  $0xEE, %xmm2, %xmm1

        /* ---- pair 3: a[i+6], a[i+7] ---- */
        movdqu  0x30(%rsi), %xmm2
        movdqa  %xmm2, %xmm3
        pslldq  $8, %xmm3
        paddq   %xmm3, %xmm2
        paddq   %xmm1, %xmm2
        movdqu  %xmm2, 0x30(%rdx)
        pshufd  $0xEE, %xmm2, %xmm1

        addq    $0x40, %rsi                 /* 8 longs = 64 bytes            */
        addq    $0x40, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

.Lafter8:
        cmpq    $2, %rdi
        jb      .Lsync

        .p2align 4
.Lloop2:                                    /* 2 elements per iteration      */
        movdqu  (%rsi), %xmm2               /* v = [a0, a1]                  */
        movdqa  %xmm2, %xmm3
        pslldq  $8, %xmm3                   /* [0, a0]                       */
        paddq   %xmm3, %xmm2                /* [a0, a0+a1]                   */
        paddq   %xmm1, %xmm2                /* + carry                       */
        movdqu  %xmm2, (%rdx)               /* out[i], out[i+1]              */
        pshufd  $0xEE, %xmm2, %xmm1         /* new carry, broadcast          */
        addq    $0x10, %rsi                 /* 2 longs = 16 bytes            */
        addq    $0x10, %rdx
        subq    $2, %rdi
        cmpq    $2, %rdi
        jae     .Lloop2

.Lsync:
        movq    %xmm1, %r9                  /* pull carry back to a GPR      */
        testq   %rdi, %rdi
        je      .Ldone

.Ltail:                                     /* 0..1 leftover, generic loop   */
        movq    (%rsi), %rax
        addq    %rax, %r9
        movq    %r9, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Ltail

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits
