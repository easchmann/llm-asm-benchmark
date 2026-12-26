/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument registers:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * All registers clobbered here are caller-saved; no stack is used.
 */

    .text
    .p2align 4
    .globl  histogram
    .type   histogram, @function
histogram:
    /* ---------- zero hist[0 .. nbins-1] ---------- */
    mov     %rdi, %r9           /* r9  = n                    */
    mov     %rcx, %r8           /* r8  = hist (saved base)    */
    mov     %rcx, %rdi          /* rdi = hist (stos dest)     */
    mov     %rdx, %rcx          /* rcx = nbins (stos count)   */
    xor     %eax, %eax          /* rax = 0 (stos value)       */
    rep stosq                   /* memset(hist, 0, nbins*8)   */

    /* ---------- count: hist[data[i]]++ ---------- */
    lea     (%rsi,%r9,8), %r10  /* r10 = one past end of data */
    mov     %r9, %rcx
    and     $-4, %rcx           /* n rounded down to mult. 4  */
    lea     (%rsi,%rcx,8), %r11 /* r11 = end of main region   */

    cmp     %r11, %rsi
    jae     .Ltail_test
    .p2align 4
.Lmain_loop:                    /* 4 elements per iteration   */
    mov     (%rsi), %rax
    incq    (%r8,%rax,8)
    mov     8(%rsi), %rax
    incq    (%r8,%rax,8)
    mov     16(%rsi), %rax
    incq    (%r8,%rax,8)
    mov     24(%rsi), %rax
    incq    (%r8,%rax,8)
    add     $32, %rsi
    cmp     %r11, %rsi
    jb      .Lmain_loop

.Ltail_test:
    cmp     %r10, %rsi
    jae     .Ldone
.Ltail_loop:                    /* remaining 0..3 elements    */
    mov     (%rsi), %rax
    incq    (%r8,%rax,8)
    add     $8, %rsi
    cmp     %r10, %rsi
    jb      .Ltail_loop

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
