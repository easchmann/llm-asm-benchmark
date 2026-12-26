/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Only caller-saved registers are used, so no calle-saved registers
 * need to be preserved.  No external functions are called.
 */
    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    /* -------- phase 1: hist[0 .. nbins-1] = 0 -------- */
    vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = {0,0,0,0}            */
    mov     %rdx, %rax              /* rax = remaining bins        */
    mov     %rcx, %r8               /* r8  = walking hist pointer  */
    cmp     $4, %rax
    jb      .Lzero_tail
    .p2align 4
.Lzero_vec:                         /* zero 4 longs per iteration  */
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    sub     $4, %rax
    cmp     $4, %rax
    jae     .Lzero_vec
.Lzero_tail:                        /* zero remaining 0..3 longs   */
    test    %rax, %rax
    jz      .Lzero_done
.Lzero_scalar:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %rax
    jnz     .Lzero_scalar
.Lzero_done:

    /* -------- phase 2: hist[data[i]]++ for i = 0 .. n-1 -------- */
    xor     %eax, %eax              /* i = 0                       */
    mov     %rdi, %r9
    and     $-4, %r9                /* n rounded down to x4        */
    jz      .Lrest_check
    .p2align 4
.Lcount4:                           /* 4 elements per iteration    */
    mov      (%rsi,%rax,8), %rdx
    mov     8(%rsi,%rax,8), %r10
    mov     16(%rsi,%rax,8), %r11
    mov     24(%rsi,%rax,8), %r8
    addq    $1, (%rcx,%rdx,8)
    addq    $1, (%rcx,%r10,8)
    addq    $1, (%rcx,%r11,8)
    addq    $1, (%rcx,%r8,8)
    add     $4, %rax
    cmp     %r9, %rax
    jb      .Lcount4
.Lrest_check:                       /* remaining 0..3 elements     */
    cmp     %rdi, %rax
    jae     .Ldone
.Lcount1:
    mov     (%rsi,%rax,8), %rdx
    addq    $1, (%rcx,%rdx,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lcount1
.Ldone:
    vzeroupper                      /* clear AVX upper state       */
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
