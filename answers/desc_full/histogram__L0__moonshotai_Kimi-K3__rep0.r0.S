    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # ------------------------------------------------------------
    # Zero hist[0 .. nbins-1], 4 longs (32 bytes) per iteration.
    # ------------------------------------------------------------
    vpxor   %ymm0, %ymm0, %ymm0          # all-zero vector
    mov     %rdx, %rax
    shr     $2, %rax                     # number of full 4-long blocks
    xor     %r8d, %r8d                   # running byte offset into hist
    test    %rax, %rax
    je      .Lzero_tail
    .p2align 4
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r8)
    add     $32, %r8
    dec     %rax
    jne     .Lzero_vec
.Lzero_tail:
    and     $3, %rdx                     # nbins % 4 remaining longs
    je      .Lzero_done
.Lzero_scalar:
    movq    $0, (%rcx,%r8)
    add     $8, %r8
    dec     %rdx
    jne     .Lzero_scalar
.Lzero_done:

    # ------------------------------------------------------------
    # for (i = 0; i < n; i++) hist[data[i]]++;
    # Main loop unrolled by 4.
    # ------------------------------------------------------------
    mov     %rdi, %rax
    shr     $2, %rax                     # n / 4 groups
    je      .Lacc_tail_setup
    .p2align 4
.Lacc_unrolled:
    mov     0(%rsi),  %r8
    mov     8(%rsi),  %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    add     $32, %rsi
    incq    (%rcx,%r8,8)
    incq    (%rcx,%r9,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    dec     %rax
    jne     .Lacc_unrolled
.Lacc_tail_setup:
    and     $3, %rdi                     # n % 4 remaining elements
    je      .Ldone
.Lacc_tail:
    mov     (%rsi), %r8
    add     $8, %rsi
    incq    (%rcx,%r8,8)
    dec     %rdi
    jne     .Lacc_tail

.Ldone:
    vzeroupper
    ret

    .size   histogram, .-histogram
