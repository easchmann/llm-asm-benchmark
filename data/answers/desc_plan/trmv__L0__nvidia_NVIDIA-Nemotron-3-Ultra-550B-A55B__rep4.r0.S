/* trmv.S - AVX2 implementation of lower-triangular matrix-vector multiply */
#include <sys/asm.h>

.section .text
.balign 32
.globl trmv
.type trmv,@function
trmv:
    /* System V AMD64 calling convention:
       rdi = n, rsi = L, rdx = x, rcx = y */

    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to dedicated registers */
    mov %rdi, %r15        /* r15 = n (constant) */
    mov %rsi, %r14        /* r14 = L base (constant) */
    mov %rdx, %r13        /* r13 = x base (constant) */
    mov %rcx, %r12        /* r12 = y base (constant) */

    /* Initialize loop variables */
    mov %r14, %rdi        /* rdi = current row pointer (starts at L) */
    mov %r12, %rbx        /* rbx = current y element pointer (starts at y) */
    mov %r15, %rcx        /* rcx = rows remaining = n */
    mov $1, %r9           /* r9 = current row length (i+1), starts at 1 */

.outer_loop:
    /* Zero accumulators */
    vxorpd %ymm0, %ymm0, %ymm0   /* vector accumulator */
    vxorpd %xmm1, %xmm1, %xmm1   /* scalar tail accumulator */

    /* Compute number of full 4-element vectors in this row */
    mov %r9, %r10
    shr $2, %r10                 /* r10 = r9 >> 2 (vector_count) */
    xor %r11, %r11               /* r11 = byte offset into current row = 0 */

    test %r10, %r10
    jz .tail_handling

.vector_loop:
    vmovupd (%rdi,%r11), %ymm2   /* load 4 doubles from L row */
    vmovupd (%r13,%r11), %ymm3   /* load 4 doubles from x */
    vmulpd %ymm3, %ymm2, %ymm2   /* multiply */
    vaddpd %ymm2, %ymm0, %ymm0   /* accumulate */
    add $32, %r11                /* advance 4*8 bytes */
    dec %r10
    jnz .vector_loop

.tail_handling:
    /* Handle remaining 0..3 elements */
    mov %r9, %r10
    and $3, %r10                 /* r10 = r9 & 3 (tail_count) */
    test %r10, %r10
    jz .horizontal_sum

.tail_loop:
    vmovsd (%rdi,%r11), %xmm2    /* load 1 double from L row */
    vmovsd (%r13,%r11), %xmm3    /* load 1 double from x */
    vmulsd %xmm3, %xmm2, %xmm2   /* multiply */
    vaddsd %xmm2, %xmm1, %xmm1   /* accumulate scalar */
    add $8, %r11
    dec %r10
    jnz .tail_loop

.horizontal_sum:
    /* Reduce ymm0 (4 doubles) to a single double in xmm0[0] */
    vextractf128 $1, %ymm0, %xmm2   /* high 128 bits */
    vaddpd %xmm2, %xmm0, %xmm0      /* add low + high -> 2 doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add -> xmm0[0]=a0+a1, xmm0[1]=a2+a3 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add again -> xmm0[0]=sum of all 4 */

    /* Add tail sum */
    vaddsd %xmm1, %xmm0, %xmm0

    /* Store result */
    vmovsd %xmm0, (%rbx)

    /* Advance to next row */
    lea (%rdi,%r15,8), %rdi   /* rdi += n*8 (next row) */
    add $8, %rbx              /* rbx += 8 (next y element) */
    inc %r9                   /* row length increases by 1 */
    dec %rcx
    jnz .outer_loop

    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmv, .-trmv
