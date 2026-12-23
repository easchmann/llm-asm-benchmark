/*
 *  void histogram(long n, const long *data, long nbins, long *hist)
 *
 *  x86-64, System V ABI:
 *      rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 *  AVX2 is only used to clear the output array (AVX2, no AVX-512).
 *  The counting itself uses plain integer code, since every element has
 *  to address a different bin and there is no scatter on x86-64.
 */

        .text
        .globl  histogram
        .type   histogram, @function
        .align  16
histogram:

        pushq   %rbx
        movq    %rdi, %rbx                     /* rbx = n                    */

        /* --------------------------------------------------------------
         * 1)  hist[0 .. nbins-1] = 0
         * -------------------------------------------------------------- */

        movq    %rcx, %r8                      /* r8  = hist                 */
        leaq    (%rcx,%rdx,8), %r9             /* r9  = end of hist          */

        cmpq    $2048, %rdx                    /* big buffer?                */
        jb      .Lzero_small

        /* large buffers: `rep stosq` avoids read-for-ownership caching     */
        movq    %rcx, %rdi
        xorl    %eax, %eax
        movq    %rdx, %rcx
        rep     stosq
        jmp     .Lzero_done

        .p2align 4
.Lzero_small:
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax                     /* rax = write pointer        */

.Lzero_head:                                   /* reach 32 byte alignment    */
        cmpq    %r9, %rax
        jae     .Lzero_done
        testq   $31, %rax
        jz      .Lzero_aligned
        movq    $0, (%rax)
        addq    $8, %rax
        jmp     .Lzero_head

.Lzero_aligned:
        movq    %r9, %rdx
        subq    %rax, %rdx                     /* remaining bytes            */
        shrq    $5, %rdx                       /* full 32 byte chunks        */
        jz      .Lzero_tail
        .p2align 4
.Lzero_loop:
        vmovdqa %ymm0, (%rax)
        addq    $32, %rax
        decq    %rdx
        jnz     .Lzero_loop

.Lzero_tail:
        cmpq    %r9, %rax
        jae     .Lzero_done
        movq    $0, (%rax)
        addq    $8, %rax
        jmp     .Lzero_tail

.Lzero_done:
        vzeroupper

        /* --------------------------------------------------------------
         * 2)  counting
         * -------------------------------------------------------------- */

        movq    %rbx, %rdi
        testq   %rdi, %rdi
        jle     .Lret
        leaq    (%rsi,%rdi,8), %r9             /* r9 = end of data           */

        /* --------------------------------------------------------------
         * 3)  cheap probe of at most 64 neighbour pairs to find out
         *     whether the data consists of long runs.  Long runs are much
         *     faster with the run aware loop (no load/store forwarding
         *     chain), everything else with the plain loop.  The probe only
         *     selects a loop, both loops are exact.
         * -------------------------------------------------------------- */

        movq    %rdi, %rdx
        decq    %rdx                           /* neighbour pairs available  */
        cmpq    $64, %rdx
        jb      1f
        movq    $64, %rdx
1:      movq    %rdx, %rdi                     /* pairs left                 */
        movq    (%rsi), %rax                   /* previous value             */
        leaq    8(%rsi), %r10                  /* scan pointer               */
        xorl    %ecx, %ecx                     /* equal pairs                */
        testq   %rdi, %rdi
        jz      2f
        .p2align 4
.Lprobe:
        movq    (%r10), %r11
        cmpq    %rax, %r11
        jne     .Lprobe_next
        incq    %rcx
.Lprobe_next:
        movq    %r11, %rax
        addq    $8, %r10
        decq    %rdi
        jnz     .Lprobe

2:      leaq    (%rcx,%rcx,4), %r10            /* 5 * equal                  */
        movq    %rdx, %rax
        shlq    $2, %rax                       /* 4 * pairs                  */
        cmpq    %rax, %r10
        jb      .Lplain                        /* < 80 % equal -> plain loop */
        /* fall through to the run aware loop                              */

        .p2align 4
.Lruns:
        movq    (%rsi), %r11                   /* bin of data[0]             */
        movq    $1, %r10                       /* its count                  */
        addq    $8, %rsi
        cmpq    %r9, %rsi
        jae     .Lruns_done                    /* n == 1                     */

        .p2align 4
.Lruns_loop:
        movq    (%rsi), %rcx
        cmpq    %r11, %rcx
        je      .Lruns_same
        movq    %r10, (%r8,%r11,8)             /* close previous run         */
        movq    %rcx, %r11                     /* start new run              */
        movq    (%r8,%rcx,8), %r10             /* current count of that bin  */
        incq    %r10
        addq    $8, %rsi
        cmpq    %r9, %rsi
        jb      .Lruns_loop
        jmp     .Lruns_done

.Lruns_same:
        incq    %r10
        addq    $8, %rsi
        cmpq    %r9, %rsi
        jb      .Lruns_loop

.Lruns_done:
        movq    %r10, (%r8,%r11,8)             /* flush last run             */
        jmp     .Lret

        .p2align 4
.Lplain:
        movq    %r9, %rdx
        subq    %rsi, %rdx
        shrq    $6, %rdx                       /* full 8 element blocks      */
        jz      .Lplain_tail

        .p2align 4
.Lplain_loop:
        movq      (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq    8 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   16 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   24 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   32 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   40 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   48 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        movq   56 (%rsi), %rcx
        incq      (%r8,%rcx,8)
        addq      $64, %rsi
        decq      %rdx
        jnz       .Lplain_loop

.Lplain_tail:
        cmpq      %r9, %rsi
        jae       .Lret
.Lplain_tail_loop:
        movq      (%rsi), %rcx
        incq      (%r8,%rcx,8)
        addq      $8, %rsi
        cmpq      %r9, %rsi
        jb        .Lplain_tail_loop

.Lret:
        popq      %rbx
        ret

        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
