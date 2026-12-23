/* void trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (only lower triangle, incl. diagonal)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses only caller-saved registers, so no prologue/epilogue is needed.
 * Each row dot product (length i+1) is vectorized with SSE2 (2 doubles per
 * register, two accumulators, 4 elements per iteration) with a scalar tail.
 */

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    xor     %r8, %r8                    # i = 0

.Louter:
    # r9 = &L[i*n]
    mov     %r8, %rax
    imul    %rdi, %rax
    lea     (%rsi,%rax,8), %r9

    lea     1(%r8), %r10                # len = i + 1

    # rax = len & ~3  (vectorized bound)
    mov     %r10, %rax
    and     $-4, %rax

    xorpd   %xmm0, %xmm0                # accumulator 0
    xorpd   %xmm1, %xmm1                # accumulator 1
    xor     %r11, %r11                  # j = 0

.Lblock:
    cmp     %rax, %r11
    jae     .Lblock_end
    movupd  (%r9,%r11,8), %xmm2
    movupd  (%rdx,%r11,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r9,%r11,8), %xmm4
    movupd  16(%rdx,%r11,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    add     $4, %r11
    jmp     .Lblock

.Lblock_end:
    addpd   %xmm1, %xmm0                # merge accumulators

.Ltail:
    cmp     %r10, %r11
    jae     .Lstore
    movsd   (%r9,%r11,8), %xmm2
    mulsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %r11
    jmp     .Ltail

.Lstore:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1               # xmm1.low = xmm0.high
    addsd   %xmm1, %xmm0                # xmm0.low = full dot product
    movsd   %xmm0, (%rcx,%r8,8)         # y[i] = result

    inc     %r8
    cmp     %rdi, %r8
    jb      .Louter

.Ldone:
    ret

    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
