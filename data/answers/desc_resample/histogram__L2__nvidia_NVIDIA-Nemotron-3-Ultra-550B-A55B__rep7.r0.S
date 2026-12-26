.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Arguments:
     *   rdi = n
     *   rsi = data
     *   rdx = nbins
     *   rcx = hist
     * All caller-saved, we can overwrite them.
     */
    mov     r8, rdi          # r8 = n
    mov     r9, rsi          # r9 = data
    mov     r10, rdx         # r10 = nbins
    mov     r11, rcx         # r11 = hist

    /* Zero-initialize hist array (nbins elements) using 32-byte AVX stores. */
    vpxor   %ymm0, %ymm0, %ymm0
    mov     rax, r10
    shr     rax, 2           # rax = nbins / 4
    test    rax, rax
    jz      1f
    .p2align 4
0:
    vmovdqu %ymm0, (%r11)
    add     $32, %r11
    dec     rax
    jnz     0b
1:
    mov     rax, r10
    and     rax, 3           # rax = nbins % 4
    test    rax, rax
    jz      2f
    .p2align 4
1:
    mov     QWORD PTR (%r11), 0
    add     $8, %r11
    dec     rax
    jnz     1b
2:
    /* Restore hist pointer (r11) to start of array. */
    lea     (%r11, %r10, -8), %r11   # r11 -= nbins*8

    /* Main loop: process data array in chunks of 4. */
    mov     rcx, r8
    shr     rcx, 2           # rcx = n / 4
    jz      3f
    .p2align 4
2:
    mov     rax, (%r9)
    add     QWORD PTR (%r11, %rax, 8), 1
    mov     rax, 8(%r9)
    add     QWORD PTR (%r11, %rax, 8), 1
    mov     rax, 16(%r9)
    add     QWORD PTR (%r11, %rax, 8), 1
    mov     rax, 24(%r9)
    add     QWORD PTR (%r11, %rax, 8), 1
    add     $32, %r9
    dec     rcx
    jnz     2b
3:
    /* Remainder elements (n % 4). */
    mov     rcx, r8
    and     rcx, 3
    jz      4f
    .p2align 4
3:
    mov     rax, (%r9)
    add     QWORD PTR (%r11, %rax, 8), 1
    add     $8, %r9
    dec     rcx
    jnz     3b
4:
    ret
.size histogram, .-histogram
