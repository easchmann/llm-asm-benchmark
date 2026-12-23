.section .text
.globl histogram
.type histogram, @function

histogram:
    /* System V AMD64 ABI arguments:
     *   %rdi = n (number of elements)
     *   %rsi = data (const long*)
     *   %rdx = nbins (number of bins)
     *   %rcx = hist (long*)
     */

    /* Move arguments to stable registers */
    movq %rcx, %r8          /* %r8 = hist base address */
    movq %rsi, %r9          /* %r9 = current data pointer */
    movq %rdi, %r10         /* %r10 = n (element count) */
    movq %rdx, %r11         /* %r11 = nbins (bin count) */

    /* Zero-initialize hist array using rep stosq (fast memzero) */
    movq %r8, %rdi          /* %rdi = hist pointer for zeroing */
    movq %r11, %rcx         /* %rcx = nbins (count of 8-byte elements) */
    xorq %rax, %rax         /* %rax = 0 */
    rep stosq               /* Zero hist[0..nbins-1] */

    /* Main histogram loop: process 4 data elements per iteration */
    movq %r10, %rcx         /* %rcx = n */
    shrq $2, %rcx           /* %rcx = n / 4 */
    jz .L_scalar_loop       /* Jump if n < 4 */

.L_vector_loop:
    /* Load 4 data elements */
    movq (%r9), %rax        /* data[0] */
    movq 8(%r9), %rdx       /* data[1] */
    movq 16(%r9), %rsi      /* data[2] */
    movq 24(%r9), %rdi      /* data[3] */

    /* Increment corresponding histogram bins */
    incq (%r8, %rax, 8)     /* hist[data[0]]++ */
    incq (%r8, %rdx, 8)     /* hist[data[1]]++ */
    incq (%r8, %rsi, 8)     /* hist[data[2]]++ */
    incq (%r8, %rdi, 8)     /* hist[data[3]]++ */

    /* Advance data pointer by 4 elements (32 bytes) */
    addq $32, %r9
    decq %rcx
    jnz .L_vector_loop

    /* Handle remaining 0-3 data elements */
.L_scalar_loop:
    andq $3, %r10           /* %r10 = n % 4 */
    jz .L_done              /* Jump if no remainder */

.L_scalar_loop_body:
    movq (%r9), %rax        /* Load data element */
    incq (%r8, %rax, 8)     /* Increment bin */
    addq $8, %r9            /* Advance data pointer */
    decq %r10
    jnz .L_scalar_loop_body

.L_done:
    ret

.size histogram, .-histogram
