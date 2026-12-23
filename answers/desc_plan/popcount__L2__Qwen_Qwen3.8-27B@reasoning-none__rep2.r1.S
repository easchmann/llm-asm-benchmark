/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * x86-64 Linux, System V calling convention
 * Uses AVX2 (VPSHUFB + byte-add reduction) and POPCNT for scalar tail.
 */

.text
.globl popcount
.type popcount, @function

/* 256-byte lookup table: LUT[i] = popcount(i) for i in 0..255 */
.align 32
LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

/* Masks for byte-wise reduction within 64-bit lanes */
.align 16
MASK1:  .quad 0x0707070707070707, 0x0707070707070707
MASK2:  .quad 0x0303030303030303, 0x0303030303030303
MASK4:  .quad 0x0101010101010101, 0x0101010101010101

popcount:
    /* Save callee-saved general-purpose registers */
    pushq   %rbx
    pushq   %rcx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save YMM0-YMM3 (256 bits each) */
    subq    $128, %rsp
    movdqu  %ymm0, (%rsp)
    movdqu  %ymm1, 32(%rsp)
    movdqu  %ymm2, 64(%rsp)
    movdqu  %ymm3, 96(%rsp)

    /* Set up loop variables */
    movq    %rdi, %r12   /* r12 = n */
    movq    $0, %rbx     /* rbx = i = 0 */

    /* Load LUT into ymm1 (256 bits) */
    leaq    LUT(%rip), %r13
    movdqu  (%r13), %ymm1

    /* Load masks */
    leaq    MASK1(%rip), %r14
    leaq    MASK2(%rip), %r15

    /* Vector loop: process 4 elements at a time while i + 4 <= n */
.LoopVector:
    /* Check if rbx + 4 <= r12 */
    movq    %rbx, %rax
    addq    $4, %rax
    cmpq    %r12, %rax
    jg      .DoneVector

    /* Load 4 unsigned longs (32 bytes) from a[i] */
    movdqu  (%rsi, %rbx, 8), %ymm0

    /* VPSHUFB: replace each byte with its popcount */
    vpshufb %ymm1, %ymm0, %ymm0

    /* Now ymm0 has 32 bytes, each is popcount of the corresponding byte (0-8).
       We need to sum every 8 bytes within each 64-bit lane.
       
       Reduction strategy:
       Step 1: Add adjacent byte pairs (within each 8-byte group)
       Step 2: Add the resulting pairs
       Step 3: Add the resulting quads
       Result: Low byte of each 64-bit lane contains the total popcount
       
       We'll use VPADBB with shifts and masks to prevent cross-lane contamination.
    */

    /* Step 1: Add byte i to byte i+1 (for i = 0,2,4,6 within each 64-bit lane)
       Shift right by 8 bits, mask to keep only the bytes that align properly.
       
       Actually, let's use a cleaner approach:
       ymm2 = ymm0
       ymm3 = ymm0 shifted right by 8 bytes, masked with MASK1
       ymm2 = ymm2 + ymm3
       
       But we don't have a byte-shift instruction. Instead, we can use:
       vpermilps? No.
       
       Let's use the standard AVX2 byte-reduction technique:
       
       Method: Use VPADBB with carefully masked shifted copies.
       
       Alternative: Since we have AVX2, let's use VPCNTDQ which counts bits 
       in each 32-bit dword. For 64-bit elements, we need to sum two 32-bit counts.
       
       Let me reconsider using VPCNTDQ:
       vpcntdq ymm0, ymm2  -> 8 x 32-bit values, each is popcount of a 32-bit dword
       Then we need to add adjacent pairs: (lane0+lane1), (lane2+lane3), etc.
       
       This might be simpler. Let's do that.
    */

    /* Use VPCNTDQ to get 32-bit popcounts */
    vpcntdq %ymm0, %ymm2

    /* Now ymm2 has 8 x 32-bit values:
       lane0 = popcount of low 32 bits of element 0
       lane1 = popcount of high 32 bits of element 0
       lane2 = popcount of low 32 bits of element 1
       lane3 = popcount of high 32 bits of element 1
       lane4 = popcount of low 32 bits of element 2
       lane5 = popcount of high 32 bits of element 2
       lane6 = popcount of low 32 bits of element 3
       lane7 = popcount of high 32 bits of element 3
       
       We need to compute:
       result[0] = lane0 + lane1
       result[1] = lane2 + lane3
       result[2] = lane4 + lane5
       result[3] = lane6 + lane7
       
       Strategy:
       1. Shuffle ymm2 to get the "other" half for each pair
       2. Add them
       3. Extract the 4 results
       
       Use VPADDD with a shuffled version.
       
       For the lower 128 bits (lanes 0-3):
       We want: new_lane0 = old_lane1, new_lane1 = old_lane0, new_lane2 = old_lane3, new_lane3 = old_lane2
       VPshufd immediate: 0xB1 (as computed earlier)
       
       For the upper 128 bits (lanes 4-7):
       We want: new_lane4 = old_lane5, new_lane5 = old_lane4, new_lane6 = old_lane7, new_lane7 = old_lane6
       Same shuffle pattern within each 128-bit half.
       
       So we can use vpshufd $0xB1 on both halves.
    */

    /* Shuffle within each 128-bit half to swap adjacent 32-bit lanes */
    vpshufd $0xB1, %ymm2, %ymm3

    /* Add the two versions */
    vpaddd  %ymm2, %ymm3, %ymm2

    /* Now ymm2 has:
       lane0 = lane0 + lane1 (popcount of element 0)
       lane1 = lane1 + lane0 (same, duplicated)
       lane2 = lane2 + lane3 (popcount of element 1)
       lane3 = lane3 + lane2 (same, duplicated)
       lane4 = lane4 + lane5 (popcount of element 2)
       lane5 = lane5 + lane4 (same, duplicated)
       lane6 = lane6 + lane7 (popcount of element 3)
       lane7 = lane7 + lane6 (same, duplicated)
       
       We need to store lanes 0, 2, 4, 6 as 64-bit values to counts.
       
       Extract each 32-bit value and store as 64-bit.
    */

    /* Store ymm2 to stack for easy extraction */
    movdqu  %ymm2, 128(%rsp)

    /* Extract and store each result */
    movd    128(%rsp), %eax      /* lane 0: popcount of element 0 */
    movq    %rax, (%rdx, %rbx, 8)

    movd    136(%rsp), %eax      /* lane 2: popcount of element 1 */
    movq    %rax, 8(%rdx, %rbx, 8)

    movd    144(%rsp), %eax      /* lane 4: popcount of element 2 */
    movq    %rax, 16(%rdx, %rbx, 8)

    movd    152(%rsp), %eax      /* lane 6: popcount of element 3 */
    movq    %rax, 24(%rdx, %rbx, 8)

    /* Update index */
    addq    $4, %rbx
    jmp     .LoopVector

.DoneVector:
    /* Scalar tail: process remaining elements (0-3) */
    cmpq    %rbx, %r12
    jge     .DoneScalar

.LoopScalar:
    movq    (%rsi, %rbx, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %rbx, 8)
    addq    $1, %rbx
    cmpq    %rbx, %r12
    jl      .LoopScalar

.DoneScalar:
    /* Epilogue: restore everything */
    movdqu  (%rsp), %ymm0
    movdqu  32(%rsp), %ymm1
    movdqu  64(%rsp), %ymm2
    movdqu  96(%rsp), %ymm3
    addq    $128, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rcx
    popq    %rbx
    ret

.size popcount, .-popcount
