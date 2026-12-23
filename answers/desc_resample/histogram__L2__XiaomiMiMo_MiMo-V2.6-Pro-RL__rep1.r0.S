/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * All temporaries used here are caller-saved, so no register saving or
 * stack frame is required.  Nothing is called.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        cld                     /* make sure the direction flag is clear   */

        /* ---------- zero hist[0 .. nbins-1] ---------- */
        movq    %rcx, %r9       /* r9  = hist base (kept for the main loop) */
        movq    %rdi, %r8       /* r8  = n                                  */
        movq    %rcx, %rdi      /* rdi = destination for stosq              */
        movq    %rdx, %rcx      /* rcx = count = nbins                      */
        xorl    %eax, %eax      /* rax = 0                                  */
        rep     stosq           /* hist[b] = 0 for 0 <= b < nbins           */

        /* rsi still points at data, r8 = n, r9 = hist */

        /* ---------- split n into 4-element blocks + a tail ---------- */
        movq    %r8, %rdi
        andq    $3, %rdi        /* rdi = n % 4   (tail elements)            */
        shrq    $2, %r8         /* r8  = n / 4   (number of blocks)         */
        je      .Ltail          /* nothing to do in the unrolled loop       */

        .p2align 4
.Lloop:
        /* load four bin indices first, so the loads overlap with the RMWs */
        movq    (%rsi),   %rax
        movq    8(%rsi),  %rdx
        movq    16(%rsi), %rcx
        movq    24(%rsi), %r10
        leaq    32(%rsi), %rsi

        incq    (%r9,%rax, 8)
        incq    (%r9,%rdx, 8)
        incq    (%r9,%rcx, 8)
        incq    (%r9,%r10, 8)

        decq    %r8
        jnz     .Lloop

        /* ---------- tail: 0..3 remaining elements ---------- */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rsi), %rax
        leaq    8(%rsi), %rsi
        incq    (%r9,%rax, 8)
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
