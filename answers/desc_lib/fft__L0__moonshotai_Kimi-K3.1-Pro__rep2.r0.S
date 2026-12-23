    .text
    .p2align 4
    .globl fft
    .type fft, @function
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* tw */
    movq    %rdx, %r14              /* current input pointer */
    movq    %rcx, %r15              /* y */

    /* Since n is a power of two, bsr(n) is exactly log2(n). */
    bsrq    %r12, %rbx              /* bits, later the stage count */

    /*
     * Bit-reversal permutation.  r9 holds the bit-reversed index.
     * It is advanced with an incremental binary carry rather than
     * reversing every index from scratch.
     */
    xorl    %r8d, %r8d              /* i = 0 */
    xorl    %r9d, %r9d              /* r = 0 */

.Lpermute:
    movq    %r9, %rax
    shlq    $4, %rax                /* 16 bytes per complex number */
    movupd  (%r14), %xmm0
    movups  %xmm0, (%r15,%rax)
    addq    $16, %r14

    incq    %r8
    cmpq    %r12, %r8
    je      .Lpermute_done

    movq    %r12, %r10
    shrq    %r10                    /* carry mask = n / 2 */

.Lreverse_carry:
    testq   %r10, %r9
    jz      .Lreverse_flip
    xorq    %r10, %r9
    shrq    %r10
    jmp     .Lreverse_carry

.Lreverse_flip:
    xorq    %r10, %r9
    jmp     .Lpermute

.Lpermute_done:
    /* End of y, in bytes, for the group loop. */
    movq    %r12, %rax
    shlq    $4, %rax
    leaq    (%r15,%rax), %r14

    testq   %rbx, %rbx               /* n == 1: no butterfly stages */
    jz      .Ldone

    movapd  .Lnegate_low(%rip), %xmm15

    movq    $2, %rbp                /* len = 2 */
    movq    $16, %rdx               /* byte distance from a[j] to b[j] */
    movq    $32, %rdi               /* byte size of one length-2 group */

    /* tw stride for j: 16 * (n / len), initially 16 * (n / 2). */
    movq    %r12, %rsi
    shlq    $3, %rsi

.Lstage:
    movq    %r15, %r8               /* base of current group */

.Lgroup:
    movq    %r8, %r10               /* a = y + 2*(s+j) */
    movq    %r13, %r11              /* current twiddle pointer */
    movq    %rbp, %rcx
    shrq    %rcx                    /* half = len / 2 */

.Lbutterfly:
    /* xmm0 = [wr, wr], xmm1 = [wi, wi]. */
    movsd   (%r11), %xmm0
    unpcklpd %xmm0, %xmm0
    movsd   8(%r11), %xmm1
    unpcklpd %xmm1, %xmm1

    /* xmm2 = [br, bi], xmm3 = [bi, br]. */
    movupd  (%r10,%rdx), %xmm2
    movapd  %xmm2, %xmm3
    shufpd  $1, %xmm3, %xmm3

    /*
     * xmm4 = [wr*br, wr*bi]
     * xmm3 = [wi*bi, wi*br]
     * Negating only the low lane and adding gives
     * xmm4 = [tr, ti].
     */
    movapd  %xmm0, %xmm4
    mulpd   %xmm2, %xmm4
    mulpd   %xmm1, %xmm3
    xorpd   %xmm15, %xmm3
    addpd   %xmm3, %xmm4

    /* Load the original a, then write b = a-t and a = a+t. */
    movupd  (%r10), %xmm5
    movapd  %xmm5, %xmm6
    subpd   %xmm4, %xmm6
    addpd   %xmm4, %xmm5
    movups  %xmm6, (%r10,%rdx)
    movups  %xmm5, (%r10)

    addq    $16, %r10
    addq    %rsi, %r11
    decq    %rcx
    jnz     .Lbutterfly

    addq    %rdi, %r8
    cmpq    %r14, %r8
    jne     .Lgroup

    decq    %rbx
    jz      .Ldone

    shlq    %rbp                    /* len *= 2 */
    shlq    %rdx                    /* a-to-b distance *= 2 */
    shlq    %rdi                    /* group size *= 2 */
    shrq    %rsi                    /* twiddle step is halved */
    jmp     .Lstage

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft

    .section .rodata
    .p2align 4
.Lnegate_low:
    .quad   0x8000000000000000
    .quad   0x0000000000000000

    .section .note.GNU-stack,"",@progbits
