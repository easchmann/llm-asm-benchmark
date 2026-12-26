/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64, GNU/AT&T syntax.
 * Entry: rdi = n, rsi = data, rdx = nbins, rcx = hist
 * Leaf function, no callee-saved registers used, no stack frame.
 */
    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:
    /* ---- Step 1: zero hist[0 .. nbins-1] ---- */
    /* rcx = hist (canonical base kept for both phases).
       rdx = nbins * 8 = byte count to clear. */
    shl     rdx, 3                  /* rdx = byteCount = nbins * 8 */
    vpxor   xmm0, xmm0, xmm0        /* zero vector; VEX zeroes all of ymm0 */

.Lzero32:
    cmp     rdx, 32
    jb      .Lzero16
    vmovdqu [rcx + rdx - 32], ymm0  /* zero 32 bytes = 4 bins */
    sub     rdx, 32
    jmp     .Lzero32

.Lzero16:
    cmp     rdx, 16
    jb      .Lzero8
    vmovdqu [rcx + rdx - 16], xmm0  /* zero 16 bytes = 2 bins */
    sub     rdx, 16

.Lzero8:
    cmp     rdx, 8
    jb      .LzeroBits
    mov     qword ptr [rcx + rdx - 8], 0    /* zero 1 bin */
    sub     rdx, 8

.LzeroBits:
    /* rdx in [0, 7]; each store works from the end of the
       not-yet-zeroed region, so addresses never overlap. */
    test    rdx, 4
    jz      1f
    mov     dword ptr [rcx + rdx - 4], 0
    sub     rdx, 4
1:
    test    rdx, 2
    jz      1f
    mov     word ptr [rcx + rdx - 2], 0
    sub     rdx, 2
1:
    test    rdx, 1
    jz      1f
    mov     byte ptr [rcx + rdx - 1], 0
1:

    /* ---- Step 2: counting loop ----
       rdi = elements remaining (i counter), rsi = data pointer,
       rcx = hist base. No bounds check: values in [0, nbins-1]. */

.Lcount4:
    cmp     rdi, 4
    jb      .Lcount1
    mov     rax, [rsi]
    inc     qword ptr [rcx + rax*8]
    add     rsi, 8
    mov     rax, [rsi]
    inc     qword ptr [rcx + rax*8]
    add     rsi, 8
    mov     rax, [rsi]
    inc     qword ptr [rcx + rax*8]
    add     rsi, 8
    mov     rax, [rsi]
    inc     qword ptr [rcx + rax*8]
    add     rsi, 8
    sub     rdi, 4
    jmp     .Lcount4

.Lcount1:
    test    rdi, rdi
    jz      .Ldone
    mov     rax, [rsi]
    inc     qword ptr [rcx + rax*8]
    add     rsi, 8
    sub     rdi, 1
    jmp     .Lcount1

.Ldone:
    vzeroupper
    ret
