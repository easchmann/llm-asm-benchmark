        .text
        .p2align 4,,15
        .globl  histogram
        .type   histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist      (System V AMD64)
 *
 * Only caller-saved registers are used, so no stack frame is needed.
 */

histogram:
        leaq    (%rsi,%rdi,8), %rdi         /* rdi = data_end                */
        movq    %rcx, %r8                   /* r8  = hist base               */
        leaq    (%rcx,%rdx,8), %r9          /* r9  = hist_end                */

        /* ---------- zero the output histogram -------------------------- */
        movq    %rdx, %rax                  /* 64-byte chunks of bins        */
        shrq    $3, %rax
        movq    %rcx, %r11                  /* r11 = write pointer           */
        xorps   %xmm0, %xmm0
        testq   %rax, %rax
        jz      .Lz_tail
        .p2align 4
.Lz_blk:
        movdqu  %xmm0, (%r11)
        movdqu  %xmm0, 16(%r11)
        movdqu  %xmm0, 32(%r11)
        movdqu  %xmm0, 48(%r11)
        addq    $64, %r11
        decq    %rax
        jnz     .Lz_blk
.Lz_tail:
        cmpq    %r9, %r11
        jae     .Lz_done
.Lz_tail_loop:
        movq    $0, (%r11)
        addq    $8, %r11
        cmpq    %r9, %r11
        jb      .Lz_tail_loop
.Lz_done:

        /* ---------- setup -------------------------------------------- */
        leaq    -64(%rdi), %r10             /* r10 = data_end - 64            */
        cmpq    $8192, %rdx                 /* hist > 64 KB -> prefetch loop  */
        jb      .Ltight8_test
        leaq    512(%rsi), %r9              /* r9 = lookahead (64 elements)   */
        jmp     .Lpf8_test

        /* ---------- prefetching loop (large working set) -------------- */
        .p2align 4
.Lpf8:
        movq    (%rsi), %rax
        movq    8(%rsi), %rdx
        movq    (%r9), %rcx
        prefetcht0 (%r8,%rcx,8)
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    16(%rsi), %rax
        movq    24(%rsi), %rdx
        movq    32(%r9), %rcx
        prefetcht0 (%r8,%rcx,8)
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rdx
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    48(%rsi), %rax
        movq    56(%rsi), %rdx
        movq    48(%r9), %rcx
        prefetcht0 (%r8,%rcx,8)
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        addq    $64, %rsi
        addq    $64, %r9
.Lpf8_test:
        cmpq    %r10, %r9                   /* r9 <= data_end-64 ?            */
        jbe     .Lpf8
        jmp     .Ltight8_test

        /* ---------- main loop: 8 elements per iteration ---------------- */
        .p2align 4
.Ltight8:
        movq    (%rsi), %rax
        movq    8(%rsi), %rdx
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    16(%rsi), %rax
        movq    24(%rsi), %rdx
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    32(%rsi), %rax
        movq    40(%rsi), %rdx
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        movq    48(%rsi), %rax
        movq    56(%rsi), %rdx
        addq    $1, (%r8,%rax,8)
        addq    $1, (%r8,%rdx,8)

        addq    $64, %rsi
.Ltight8_test:
        cmpq    %r10, %rsi                  /* rsi <= data_end-64 ?           */
        jbe     .Ltight8

        /* ---------- 0 .. 7 leftover elements -------------------------- */
        cmpq    %rdi, %rsi
        jae     .Ldone
.Ltail:
        movq    (%rsi), %rax
        addq    $1, (%r8,%rax,8)
        addq    $8, %rsi
        cmpq    %rdi, %rsi
        jb      .Ltail
.Ldone:
        ret

        .size   histogram, .-histogram
