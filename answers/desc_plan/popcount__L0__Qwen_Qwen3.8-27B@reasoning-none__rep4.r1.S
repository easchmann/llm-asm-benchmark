/* popcount - count set bits in each element of a, store to counts
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * Uses AVX2 for vector loads/stores of 4 elements, scalar branchless
 * bit-twiddling popcount for each element.
 */

    .text
    .globl popcount
    .p2align 4

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, %r12      /* r12 = n */
    movq    %rsi, %r13      /* r13 = a (ptr) */
    movq    %rdx, %r14      /* r14 = counts (ptr) */

    /* Check if we can do at least one 4-element block */
    cmpq    $4, %r12
    jl      .Ltail_only

.Lmain_loop:
    /* Load 4 unsigned longs (32 bytes) from a */
    vmovdqu (%r13), %ymm0

    /* Extract 4 x 64-bit values into GPRs */
    vmovq   %xmm0, %rax          /* element 0 */
    vpextrq $1, %ymm0, %rcx      /* element 1 */
    vpextrq $2, %ymm0, %rdx      /* element 2 */
    vpextrq $3, %ymm0, %r8       /* element 3 */

    /* --- Popcount element 0 (%rax) --- */
    movq    %rax, %r9
    shrq    $1, %r9
    andq    $0x5555555555555555, %r9
    subq    %r9, %rax
    movq    %rax, %r9
    shrq    $2, %r9
    andq    $0x3333333333333333, %r9
    andq    $0x3333333333333333, %rax
    addq    %r9, %rax
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    /* Sum 8 nibbles */
    movq    %rax, %r9
    shrq    $32, %r9
    addq    %r9, %rax
    andq    $0x0000000F0000000F, %rax
    movq    %rax, %r9
    shrq    $16, %r9
    addq    %r9, %rax
    andq    $0x0000000F0000000F, %rax
    movq    %rax, %r9
    shrq    $8, %r9
    addq    %r9, %rax
    andq    $0x00000000000000FF, %rax

    /* --- Popcount element 1 (%rcx) --- */
    movq    %rcx, %r9
    shrq    $1, %r9
    andq    $0x5555555555555555, %r9
    subq    %r9, %rcx
    movq    %rcx, %r9
    shrq    $2, %r9
    andq    $0x3333333333333333, %r9
    andq    $0x3333333333333333, %rcx
    addq    %r9, %rcx
    movq    %rcx, %r9
    shrq    $4, %r9
    addq    %r9, %rcx
    andq    $0x0F0F0F0F0F0F0F0F, %rcx
    movq    %rcx, %r9
    shrq    $32, %r9
    addq    %r9, %rcx
    andq    $0x0000000F0000000F, %rcx
    movq    %rcx, %r9
    shrq    $16, %r9
    addq    %r9, %rcx
    andq    $0x0000000F0000000F, %rcx
    movq    %rcx, %r9
    shrq    $8, %r9
    addq    %r9, %rcx
    andq    $0x00000000000000FF, %rcx

    /* --- Popcount element 2 (%rdx) --- */
    movq    %rdx, %r9
    shrq    $1, %r9
    andq    $0x5555555555555555, %r9
    subq    %r9, %rdx
    movq    %rdx, %r9
    shrq    $2, %r9
    andq    $0x3333333333333333, %r9
    andq    $0x3333333333333333, %rdx
    addq    %r9, %rdx
    movq    %rdx, %r9
    shrq    $4, %r9
    addq    %r9, %rdx
    andq    $0x0F0F0F0F0F0F0F0F, %rdx
    movq    %rdx, %r9
    shrq    $32, %r9
    addq    %r9, %rdx
    andq    $0x0000000F0000000F, %rdx
    movq    %rdx, %r9
    shrq    $16, %r9
    addq    %r9, %rdx
    andq    $0x0000000F0000000F, %rdx
    movq    %rdx, %r9
    shrq    $8, %r9
    addq    %r9, %rdx
    andq    $0x00000000000000FF, %rdx

    /* --- Popcount element 3 (%r8) --- */
    movq    %r8, %r9
    shrq    $1, %r9
    andq    $0x5555555555555555, %r9
    subq    %r9, %r8
    movq    %r8, %r9
    shrq    $2, %r9
    andq    $0x3333333333333333, %r9
    andq    $0x3333333333333333, %r8
    addq    %r9, %r8
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    andq    $0x0F0F0F0F0F0F0F0F, %r8
    movq    %r8, %r9
    shrq    $32, %r9
    addq    %r9, %r8
    andq    $0x0000000F0000000F, %r8
    movq    %r8, %r9
    shrq    $16, %r9
    addq    %r9, %r8
    andq    $0x0000000F0000000F, %r8
    movq    %r8, %r9
    shrq    $8, %r9
    addq    %r9, %r8
    andq    $0x00000000000000FF, %r8

    /* Pack 4 results into YMM and store */
    vmovq   %rax, %xmm0
    vmovq   %rcx, %xmm1
    vinserti128 $1, %xmm1, %xmm0, %ymm1
    vmovq   %rdx, %xmm2
    vmovq   %r8, %xmm3
    vinserti128 $1, %xmm3, %xmm2, %ymm2
    vinserti128 $1, %ymm2, %ymm1, %ymm3
    vmovdqu %ymm3, (%r14)

    /* Update pointers */
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12

    cmpq    $4, %r12
    jge     .Lmain_loop

.Ltail_only:
    /* Tail loop: process remaining elements one by one */
    testq   %r12, %r12
    jz      .Ldone

.Ltail_loop:
    movq    (%r13), %rax

    /* Branchless popcount on %rax */
    movq    %rax, %r9
    shrq    $1, %r9
    andq    $0x5555555555555555, %r9
    subq    %r9, %rax
    movq    %rax, %r9
    shrq    $2, %r9
    andq    $0x3333333333333333, %r9
    andq    $0x3333333333333333, %rax
    addq    %r9, %rax
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    movq    %rax, %r9
    shrq    $32, %r9
    addq    %r9, %rax
    andq    $0x0000000F0000000F, %rax
    movq    %rax, %r9
    shrq    $16, %r9
    addq    %r9, %rax
    andq    $0x0000000F0000000F, %rax
    movq    %rax, %r9
    shrq    $8, %r9
    addq    %r9, %rax
    andq    $0x00000000000000FF, %rax

    movq    %rax, (%r14)

    addq    $8, %r13
    addq    $8, %r14
    subq    $1, %r12
    jnz     .Ltail_loop

.Ldone:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
