/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Three pieces:
 *   1) fast (AVX) zeroing of hist[0..nbins-1]
 *   2) nbins <= 4  : counts kept in a 4-lane ymm register (no RMWs at all)
 *   3) nbins >= 5  : unrolled scalar increments (arbitrary grouping)
 */

        .text
        .p2align 5
        .globl  histogram
        .type   histogram, @function
histogram:

        /* ---------------------------------------------------------- */
        /* zero hist[0 .. nbins-1]                                    */
        /* ---------------------------------------------------------- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rdx, %r8               /* remaining bins            */
        movq    %rcx, %r9               /* store pointer             */
        cmpq    $8, %r8
        jb      .Lzero_tail
        .p2align 4
.Lzero8:
        vmovdqu %ymm0,  0(%r9)          /* 8 bins per iteration       */
        vmovdqu %ymm0, 32(%r9)
        addq    $64, %r9
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lzero8
.Lzero_tail:
        testq   %r8, %r8
        jz      .Lzero_done
        cmpq    $4, %r8
        jb      .Lzero_lt4
        vmovdqu %ymm0,  0(%r9)          /* 4 bins                     */
        addq    $32, %r9
        subq    $4, %r8
.Lzero_lt4:
        cmpq    $2, %r8
        jb      .Lzero_lt2
        vmovdqu %xmm0,  0(%r9)          /* 2 bins                     */
        addq    $16, %r9
        subq    $2, %r8
.Lzero_lt2:
        testq   %r8, %r8
        jz      .Lzero_done
        movq    $0,     0(%r9)          /* 1 bin                      */
.Lzero_done:

        /* every value is 0 when nbins == 1                          */
        cmpq    $1, %rdx
        je      .Lone

        /* ---------------------------------------------------------- */
        /* dispatch                                                    */
        /* ---------------------------------------------------------- */
        cmpq    $4, %rdx
        ja      .Lgeneral

        /* ---------------------------------------------------------- */
        /* nbins <= 4: 4-lane vector histogram                         */
        /* ---------------------------------------------------------- */
.Lfast4:
        vpxor   %ymm4, %ymm4, %ymm4            /* counts              */
        vmovdqu .LC0(%rip), %ymm8               /* [0 0 0 0]           */
        vmovdqu .LC1(%rip), %ymm9               /* [1 1 1 1]           */
        vmovdqu .LC2(%rip), %ymm10              /* [2 2 2 2]           */
        vmovdqu .LC3(%rip), %ymm11              /* [3 3 3 3]           */
        movq    %rdi, %r8                       /* remaining elements  */
        movq    %rsi, %r10                      /* current data ptr    */
        cmpq    $4, %r8
        jb      .Lfast4_tail
        .p2align 4
.Lfast4_loop:
        vmovdqu   0(%r10), %ymm12               /* 4 data values       */
        vpcmpeqq %ymm8,  %ymm12, %ymm13         /* lane is bin 0?      */
        vpsubq   %ymm13, %ymm4,  %ymm4          /* -1 == +1            */
        vpcmpeqq %ymm9,  %ymm12, %ymm13
        vpsubq   %ymm13, %ymm4,  %ymm4
        vpcmpeqq %ymm10, %ymm12, %ymm13
        vpsubq   %ymm13, %ymm4,  %ymm4
        vpcmpeqq %ymm11, %ymm12, %ymm13
        vpsubq   %ymm13, %ymm4,  %ymm4
        addq    $32, %r10
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lfast4_loop

.Lfast4_tail:
        movq    %r8, %r11                       /* keep leftovers safe */
        /* commit vector counts first, then scalar leftovers          */
        cmpq    $4, %rdx
        jne     .Lfast4_commit_small
        vmovdqu %ymm4, 0(%rcx)
        jmp     .Lfast4_scalar_tail

.Lfast4_commit_small:
        subq    $32, %rsp                       /* scratch             */
        vmovdqu %ymm4, 0(%rsp)
        xorl    %eax, %eax
.Lfast4_copy:
        movq    0(%rsp,%rax,8), %r8
        movq    %r8, 0(%rcx,%rax,8)
        addq    $1, %rax
        cmpq    %rdx, %rax
        jb      .Lfast4_copy
        addq    $32, %rsp

.Lfast4_scalar_tail:
        testq   %r11, %r11
        jz      .Ldone
.Lfast4_t1:
        movq    0(%r10), %rax
        addq    $1, (%rcx,%rax,8)
        addq    $8, %r10
        subq    $1, %r11
        jnz     .Lfast4_t1
        jmp     .Ldone

        /* ---------------------------------------------------------- */
        /* nbins >= 5: unrolled counting loop                           */
        /* r9 = hist base, r10 = data ptr, r8 = remaining count         */
        /* ---------------------------------------------------------- */
        .p2align 4
.Lgeneral:
        movq    %rcx, %r9
        movq    %rsi, %r10
        movq    %rdi, %r8
        cmpq    $4, %r8
        jb      .Lgen_tail
        .p2align 4
.Lgen4:
        movq    0(%r10),   %rax
        movq    8(%r10),   %r11
        movq    16(%r10),  %rdx
        movq    24(%r10),  %rsi
        addq    $1, (%r9,%rax,  8)
        addq    $1, (%r9,%r11, 8)
        addq    $1, (%r9,%rdx,  8)
        addq    $1, (%r9,%rsi,  8)
        addq    $32, %r10
        subq    $4, %r8
        cmpq    $4, %r8
        jae     .Lgen4
.Lgen_tail:
        testq   %r8, %r8
        jz      .Ldone
.Lgen_t1:
        movq    0(%r10), %rax
        addq    $1, (%r9,%rax,8)
        addq    $8, %r10
        subq    $1, %r8
        jnz     .Lgen_t1
        jmp     .Ldone

        /* ---------------------------------------------------------- */
.Lone:
        movq    %rdi, (%rcx)                    /* hist[0] = n         */

.Ldone:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .rodata
        .p2align 5
.LC0:   .quad 0, 0, 0, 0
.LC1:   .quad 1, 1, 1, 1
.LC2:   .quad 2, 2, 2, 2
.LC3:   .quad 3, 3, 3, 3

        .section .note.GNU-stack,"",@progbits
