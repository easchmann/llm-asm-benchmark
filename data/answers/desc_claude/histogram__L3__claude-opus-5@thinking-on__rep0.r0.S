/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Counts occurrences of each value in data[0..n-1] into hist[0..nbins-1].
 * All values in data are guaranteed to be in [0, nbins-1].
 */

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
        /* ---- phase 1: zero the hist[] array ---- */
        xorps   %xmm0, %xmm0
        mov     %rdx, %rax              /* remaining bins          */
        mov     %rcx, %r8               /* cursor into hist        */

        cmp     $8, %rax
        jl      .Lz_2
    .p2align 4
.Lz_8:
        movups  %xmm0,   (%r8)
        movups  %xmm0, 16(%r8)
        movups  %xmm0, 32(%r8)
        movups  %xmm0, 48(%r8)
        add     $64, %r8
        sub     $8, %rax
        cmp     $8, %rax
        jge     .Lz_8

.Lz_2:
        cmp     $2, %rax
        jl      .Lz_1
    .p2align 4
.Lz_2loop:
        movups  %xmm0, (%r8)
        add     $16, %r8
        sub     $2, %rax
        cmp     $2, %rax
        jge     .Lz_2loop

.Lz_1:
        test    %rax, %rax
        je      .Lcount
        movq    $0, (%r8)

        /* ---- phase 2: accumulate counts ---- */
.Lcount:
        test    %rdi, %rdi
        jle     .Ldone

        xor     %rax, %rax              /* i = 0                   */
        mov     %rdi, %r9
        and     $-4, %r9                /* n rounded down to mult of 4 */
        je      .Ltail

    .p2align 4
.Lloop4:
        mov       (%rsi,%rax,8), %r10
        mov      8(%rsi,%rax,8), %r11
        incq    (%rcx,%r10,8)
        mov     16(%rsi,%rax,8), %r10
        incq    (%rcx,%r11,8)
        mov     24(%rsi,%rax,8), %r11
        incq    (%rcx,%r10,8)
        incq    (%rcx,%r11,8)
        add     $4, %rax
        cmp     %r9, %rax
        jb      .Lloop4

.Ltail:
        cmp     %rdi, %rax
        jge     .Ldone
    .p2align 4
.Ltailloop:
        mov     (%rsi,%rax,8), %r10
        incq    (%rcx,%r10,8)
        inc     %rax
        cmp     %rdi, %rax
        jl      .Ltailloop

.Ldone:
        ret
        .size   histogram, .-histogram
        .section .note.GNU-stack,"",@progbits
