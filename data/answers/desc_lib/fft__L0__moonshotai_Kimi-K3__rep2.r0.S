        .text
        .globl  fft
        .type   fft, @function
        .p2align 4, 0x90

fft:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* bits = number of times (n - 1) can be shifted right */
        xorl    %r8d, %r8d
        leaq    -1(%rdi), %r9
.Lbits_test:
        testq   %r9, %r9
        jz      .Lbits_done
        incq    %r8
        shrq    %r9
        jmp     .Lbits_test
.Lbits_done:

        /* Bit-reversed permutation of x into y. */
        xorl    %r9d, %r9d              /* i = 0 */
.Lperm_test:
        cmpq    %rdi, %r9
        jae     .Lperm_done

        movq    %r9, %r10              /* remaining input bits */
        xorl    %r11d, %r11d           /* reversed index */
        xorl    %eax, %eax             /* b = 0 */
.Lrev_test:
        cmpq    %r8, %rax
        jae     .Lrev_done
        addq    %r11, %r11
        testq   $1, %r10
        jz      .Lno_rev_bit
        orq     $1, %r11
.Lno_rev_bit:
        shrq    %r10
        incq    %rax
        jmp     .Lrev_test
.Lrev_done:

        movq    %r9, %rax
        shlq    $4, %rax
        movupd  (%rdx,%rax,1), %xmm0
        movq    %r11, %r10
        shlq    $4, %r10
        movupd  %xmm0, (%rcx,%r10,1)

        incq    %r9
        jmp     .Lperm_test
.Lperm_done:

        /* len = 2, step = n / 2 */
        movl    $2, %r8d
        cmpq    %rdi, %r8
        ja      .Lfft_done
        movq    %rdi, %r10
        shrq    $1, %r10

.Lstage_loop:
        movq    %r8, %r9               /* half = len / 2 */
        shrq    $1, %r9
        movq    %r9, %r14              /* half in bytes */
        shlq    $4, %r14
        movq    %r10, %r12             /* tw stride in bytes */
        shlq    $4, %r12

        xorl    %r11d, %r11d           /* s = 0 */
.Lblock_test:
        cmpq    %rdi, %r11
        jae     .Lstage_done

        movq    %rsi, %rbx             /* current twiddle */
        xorl    %eax, %eax             /* j = 0 */
        movq    %r11, %rdx
        shlq    $4, %rdx
        leaq    (%rcx,%rdx,1), %r13    /* a = y + 16*s */

.Lj_test:
        cmpq    %r9, %rax
        jae     .Lblock_done

        movsd   (%r13,%r14,1), %xmm0   /* b[0] */
        movsd   8(%r13,%r14,1), %xmm1  /* b[1] */
        movsd   (%rbx), %xmm2          /* wr */
        movsd   8(%rbx), %xmm3         /* wi */

        movapd  %xmm2, %xmm4
        mulsd   %xmm0, %xmm4           /* wr * b[0] */
        movapd  %xmm3, %xmm5
        mulsd   %xmm1, %xmm5           /* wi * b[1] */
        subsd   %xmm5, %xmm4           /* tr */

        movapd  %xmm2, %xmm5
        mulsd   %xmm1, %xmm5           /* wr * b[1] */
        movapd  %xmm3, %xmm6
        mulsd   %xmm0, %xmm6           /* wi * b[0] */
        addsd   %xmm6, %xmm5           /* ti */

        movsd   (%r13), %xmm6          /* a[0] */
        movsd   8(%r13), %xmm7         /* a[1] */

        movapd  %xmm6, %xmm8
        subsd   %xmm4, %xmm8           /* new b[0] */
        movapd  %xmm7, %xmm9
        subsd   %xmm5, %xmm9           /* new b[1] */
        addsd   %xmm4, %xmm6           /* new a[0] */
        addsd   %xmm5, %xmm7           /* new a[1] */

        movsd   %xmm8, (%r13,%r14,1)
        movsd   %xmm9, 8(%r13,%r14,1)
        movsd   %xmm6, (%r13)
        movsd   %xmm7, 8(%r13)

        addq    %r12, %rbx
        addq    $16, %r13
        incq    %rax
        jmp     .Lj_test

.Lblock_done:
        addq    %r8, %r11
        jmp     .Lblock_test

.Lstage_done:
        addq    %r8, %r8               /* len *= 2 */
        shrq    $1, %r10               /* step /= 2 */
        cmpq    %rdi, %r8
        jbe     .Lstage_loop

.Lfft_done:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
