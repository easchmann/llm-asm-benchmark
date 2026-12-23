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

    /* Zero-initialize hist array using AVX (256-bit = 4 x 64-bit integers) */
    vxorpd %ymm0, %ymm0, %ymm0    /* %ymm0 = 0 */

    /* Vector zeroing: process 4 bins per iteration */
    movq %r11, %rcx         /* %rcx = nbins */
    shrq $2, %rcx           /* %rcx = nbins / 4 */
    jz .L_zero_scalar       /* Jump if nbins < 4 */

    movq %r8, %rdi          /* %rdi = current hist pointer for zeroing */
.L_zero_vector:
    vmovupd %ymm0, (%rdi)   /* Store 4 zeros (32 bytes) */
    addq $32, %rdi          /* Advance pointer by 32 bytes */
    decq %rcx
    jnz .L_zero_vector

    /* Scalar zeroing: handle remaining 0-3 bins */
.L_zero_scalar:
    andq $3, %r11           /* %r11 = nbins % 4 */
    jz .L_main_loop_setup   /* Jump if no remainder */

.L_zero_scalar_loop:
    movq $0, (%rdi)         /* Store single zero */
    addq $8, %rdi           /* Advance pointer by 8 bytes */
    decq %r11
    jnz .L_zero_scalar_loop

    /* Main histogram loop: process 4 data elements per iteration */
.L_main_loop_setup:
    movq %r10, %rcx         /* %rcx = n */
    shrq $2, %rcx           /* %rcx = n / 4 */
    jz .L_scalar_loop       /* Jump if n < 4 */

.L_vector_loop:
    /* Load 4 data elements (scalar loads) */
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
