/*
 * sort8 - sort consecutive groups of 8 64-bit integers in place
 * 
 * System V AMD64 calling convention:
 *   RDI = n (number of elements, multiple of 8)
 *   RSI = a (pointer to array)
 */

.section .text
.global sort8
.type sort8, @function
.align 16

sort8:
    /* Prologue - save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Parameters: RDI = n, RSI = a */
    movq    %rdi, %r10        /* r10 = n (remaining count) */
    movq    %rsi, %r11        /* r11 = base pointer */

    testq   %r10, %r10
    jz      .Ldone

    /* Main loop - process 8 elements at a time */
    .align 16
.Lloop:
    /* Load 8 elements from memory */
    vmovdqu (%r11), %ymm0     /* load 8 x 64-bit = 256 bits */

    /* Sort the 8 elements in ymm0 using sorting network */
    /* We'll use a Batcher's odd-even mergesort network for 8 elements */
    /* Comparators: (0,1) (2,3) (4,5) (6,7) */
    vmovdqa %ymm0, %ymm1
    vpermq  $0b10110001, %ymm0, %ymm2   /* swap adjacent pairs */
    vminpd  %ymm2, %ymm1, %ymm3         /* min of each pair */
    vmaxpd  %ymm2, %ymm1, %ymm4         /* max of each pair */
    vpermq  $0b10110001, %ymm4, %ymm4   /* swap back max */
    vblendpd $0x55, %ymm3, %ymm4, %ymm0 /* combine: min in even, max in odd */

    /* Comparators: (0,2) (1,3) (4,6) (5,7) */
    vmovdqa %ymm0, %ymm1
    vpermq  $0b01001110, %ymm0, %ymm2   /* swap elements 0<->2, 1<->3, 4<->6, 5<->7 */
    vminpd  %ymm2, %ymm1, %ymm3
    vmaxpd  %ymm2, %ymm1, %ymm4
    vpermq  $0b01001110, %ymm4, %ymm4
    vblendpd $0x33, %ymm3, %ymm4, %ymm0 /* blend pairs */

    /* Comparators: (2,4) (3,5) */
    vmovdqa %ymm0, %ymm1
    vpermq  $0b00100100, %ymm0, %ymm2   /* swap 2<->4, 3<->5 */
    vminpd  %ymm2, %ymm1, %ymm3
    vmaxpd  %ymm2, %ymm1, %ymm4
    vpermq  $0b00100100, %ymm4, %ymm4
    vblendpd $0x0F, %ymm3, %ymm4, %ymm0 /* blend quads */

    /* Comparators: (1,2) (3,4) (5,6) */
    vmovdqa %ymm0, %ymm1
    vpermq  $0b10011001, %ymm0, %ymm2   /* swap 1<->2, 3<->4, 5<->6 */
    vminpd  %ymm2, %ymm1, %ymm3
    vmaxpd  %ymm2, %ymm1, %ymm4
    vpermq  $0b10011001, %ymm4, %ymm4
    vblendpd $0xAA, %ymm3, %ymm4, %ymm0 /* blend */

    /* Store sorted 8 elements back to memory */
    vmovdqu %ymm0, (%r11)

    /* Advance to next group */
    addq    $64, %r11         /* 8 * 8 = 64 bytes */
    subq    $8, %r10
    jnz     .Lloop

.Ldone:
    /* Epilogue - restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size sort8, .-sort8
