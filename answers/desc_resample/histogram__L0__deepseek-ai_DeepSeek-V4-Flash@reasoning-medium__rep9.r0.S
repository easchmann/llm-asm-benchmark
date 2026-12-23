/* x86-64 histogram implementation (AT&T syntax) */
    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* Arguments:
       RDI = n (long)
       RSI = data (const long*)
       RDX = nbins (long)
       RCX = hist (long*)
    */

    /* -- Zero out hist[0 .. nbins-1] -- */
    mov %rdx, %r8          /* r8 = nbins */
    mov %rcx, %r9          /* r9 = hist base */

    /* Full 4-element blocks for vector stores */
    mov %r8, %r10
    and $-4, %r10          /* r10 = nbins & ~3 */
    xor %eax, %eax         /* i = 0 */
    test %r10, %r10
    jz  .Lzero_rem

    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%r9,%rax,8)
    add $4, %rax
    cmp %r10, %rax
    jb  .Lzero_vec

.Lzero_rem:
    /* Scalar zero for tail */
    mov %r8, %r11
    and $3, %r11           /* r11 = nbins % 4 */
    test %r11, %r11
    jz  .Ldone_zero

.Lzero_scalar:
    movq $0, (%r9,%rax,8)
    inc %rax
    dec %r11
    jnz .Lzero_scalar

.Ldone_zero:

    /* -- Histogram computation -- */
    mov %rdi, %r8          /* r8 = n */
    mov %rsi, %r10         /* r10 = data base */

    /* Process 4 elements per iteration */
    mov %r8, %rsi
    and $-4, %rsi          /* rsi = n & ~3 = full 4-element blocks */
    mov %r8, %rdi
    and $3, %rdi           /* rdi = n % 4 */

    xor %r11, %r11         /* i = 0 */
    test %rsi, %rsi
    jz  .Ldata_rem

.Ldata_vec:
    /* Load four data[i] ... data[i+3] */
    movq (%r10,%r11,8), %rax
    movq 8(%r10,%r11,8), %rcx
    movq 16(%r10,%r11,8), %rdx
    movq 24(%r10,%r11,8), %r8

    /* Increment corresponding hist counters */
    incq (%r9,%rax,8)
    incq (%r9,%rcx,8)
    incq (%r9,%rdx,8)
    incq (%r9,%r8,8)

    add $4, %r11
    cmp %rsi, %r11
    jb  .Ldata_vec

.Ldata_rem:
    /* Handle remaining elements (0..3) */
    test %rdi, %rdi
    jz  .Ldone

.Ldata_rem_loop:
    movq (%r10,%r11,8), %rax
    incq (%r9,%rax,8)
    inc %r11
    dec %rdi
    jnz .Ldata_rem_loop

.Ldone:
    ret

    .size histogram, .-histogram
