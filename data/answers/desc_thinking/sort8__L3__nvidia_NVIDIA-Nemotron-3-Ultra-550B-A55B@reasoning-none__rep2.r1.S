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
    /* Parameters: RDI = n, RSI = a */
    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rsi, %rax        /* current pointer */
    movq    %rdi, %rcx        /* remaining count */
    shrq    $3, %rcx          /* number of groups (n/8) */

    .align 16
.Lloop:
    /* Load 8 elements (64 bytes) */
    vmovdqu (%rax), %ymm0

    /* --- Comparator Stage 1: (0,1) (2,3) (4,5) (6,7) --- */
    vpermq  $0b10110001, %ymm0, %ymm1   /* swap adjacent lanes */
    vpcmpgtq %ymm1, %ymm0, %ymm2        /* mask: original > swapped */
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3  /* ymm3 = min(original, swapped) */
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4  /* ymm4 = max(original, swapped) */
    vpermq  $0b10110001, %ymm4, %ymm4   /* swap max back to odd lanes */
    vblendpd $0x55, %ymm3, %ymm4, %ymm0 /* combine: min in even, max in odd */

    /* --- Comparator Stage 2: (0,2) (1,3) (4,6) (5,7) --- */
    vpermq  $0b01001110, %ymm0, %ymm1   /* swap 0<->2, 1<->3, 4<->6, 5<->7 */
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpermq  $0b01001110, %ymm4, %ymm4
    vblendpd $0x33, %ymm3, %ymm4, %ymm0 /* blend pairs */

    /* --- Comparator Stage 3: (2,4) (3,5) --- */
    vpermq  $0b00100100, %ymm0, %ymm1   /* swap 2<->4, 3<->5 */
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpermq  $0b00100100, %ymm4, %ymm4
    vblendpd $0x0F, %ymm3, %ymm4, %ymm0 /* blend quads */

    /* --- Comparator Stage 4: (1,2) (3,4) (5,6) --- */
    vpermq  $0b10011001, %ymm0, %ymm1   /* swap 1<->2, 3<->4, 5<->6 */
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm3
    vblendvpd %ymm2, %ymm0, %ymm1, %ymm4
    vpermq  $0b10011001, %ymm4, %ymm4
    vblendpd $0xAA, %ymm3, %ymm4, %ymm0 /* final blend */

    /* Store sorted 8 elements */
    vmovdqu %ymm0, (%rax)

    /* Next group */
    addq    $64, %rax
    decq    %rcx
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
