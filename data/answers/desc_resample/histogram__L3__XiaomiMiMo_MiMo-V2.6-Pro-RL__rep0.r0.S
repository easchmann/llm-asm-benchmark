/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * Counts how many times each value 0..nbins-1 occurs in data[0..n-1]
 * and stores the count for bin b in hist[b].
 *
 * System V AMD64:  rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
 *
 * All values in data are guaranteed to be in [0, nbins-1]; data and hist
 * do not overlap.
 */

        .text
        .p2align 4
        .globl  histogram
        .type   histogram, @function

histogram:
        /* -------- trivial case: only one bin -> hist[0] = n -------- */
        cmpq    $1, %rdx
        je      .Lsingle

        /* ---------------- zero hist[0 .. nbins-1] ------------------ */
        /* r8  = write cursor into hist                              */
        /* r9  = counter of bins still to be zeroed                  */
        /* rax = number of 32-byte (4 bins) blocks                   */
        movq    %rcx, %r8
        movq    %rdx, %r9
        movq    %rdx, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Lzero_tail

        vpxor   %ymm0, %ymm0, %ymm0
.Lzero_vec:
        vmovdqu %ymm0, (%r8)
        addq    $32, %r8
        decq    %rax
        jnz     .Lzero_vec

        andq    $3, %r9                 /* nbins % 4 bins left       */
        testq   %r9, %r9
        jz      .Lzero_done

.Lzero_tail:                            /* 1..3 bins (or all bins    */
        movq    $0, (%r8)               /* when nbins < 4)           */
        addq    $8, %r8
        decq    %r9
        jnz     .Lzero_tail

.Lzero_done:
        vzeroupper

        /* ----------------------- counting ------------------------- */
        cmpq    $4, %rdi
        jb      .Ltail

        .p2align 4
.Lcount4:
        movq    (%rsi), %rax            /* 4 independent data loads  */
        movq    8(%rsi), %r10
        movq    16(%rsi), %r11
        movq    24(%rsi), %r9
        addq    $32, %rsi

        addq    $1, (%rcx,%rax,8)       /* 4 independent updates     */
        addq    $1, (%rcx,%r10,8)
        addq    $1, (%rcx,%r11,8)
        addq    $1, (%rcx,%r9,8)

        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lcount4

.Ltail:                                 /* n % 4 elements left       */
        testq   %rdi, %rdi
        jz      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        addq    $8, %rsi
        addq    $1, (%rcx,%rax,8)
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        ret

.Lsingle:
        movq    %rdi, (%rcx)            /* hist[0] = n               */
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
