/*
 * popcount - Compute population count for array of 64-bit integers
 * 
 * void popcount(long n, const unsigned long *a, long *counts)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n (number of elements)
 *   rsi = a (input array of unsigned long)
 *   rdx = counts (output array of long)
 * 
 * Uses AVX2 for 256-bit vectorized population count with PSHUFB-based lookup table.
 * Processes 4 elements per iteration (256 bits = 4 x 64 bits).
 */
.file "popcount.c"
.text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* Save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        /* n */
    movq    %rsi, %r12        /* a */
    movq    %rdx, %r13        /* counts */
    
    testq   %rbp, %rbp
    jle     .Ldone

    /* 
     * AVX2 PSHUFB-based popcount lookup table for 4-bit nibbles
     * Table: popcount[0..15] = {0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4}
     * Broadcast across all 32 bytes of YMM register
     */
    vmovdqa .Lpopcnt_table(%rip), %ymm15

    /* Process 4 elements per iteration (256 bits = 4 x 64 bits) */
    movq    %rbp, %rax
    shrq    $2, %rax          /* n / 4 */
    testq   %rax, %rax
    je      .Lscalar_loop

.Lvector_loop:
    /* Load 4 x 64-bit elements from a */
    vmovdqu (%r12), %ymm0
    addq    $32, %r12

    /* 
     * Compute popcount using PSHUFB lookup table method:
     * 1. Split each byte into low and high nibbles
     * 2. Use PSHUFB to lookup popcount for each nibble
     * 3. Sum the two nibble counts per byte
     * 4. Horizontal sum across bytes to get 64-bit popcounts
     */
    
    /* Copy for low nibble processing */
    vmovdqa %ymm0, %ymm1
    
    /* Extract low nibbles (bits 0-3) */
    vandps  .Lmask_low(%rip), %ymm0, %ymm0      /* ymm0 = low nibbles */
    
    /* Extract high nibbles (bits 4-7) - shift right by 4 */
    vpsrlw  $4, %ymm1, %ymm1                    /* ymm1 = high nibbles */
    vandps  .Lmask_low(%rip), %ymm1, %ymm1      /* mask to be safe */
    
    /* Lookup popcount for low nibbles */
    vpermb  %ymm0, %ymm15, %ymm0                /* ymm0 = popcount(low_nibble) */
    /* Lookup popcount for high nibbles */
    vpermb  %ymm1, %ymm15, %ymm1                /* ymm1 = popcount(high_nibble) */
    
    /* Sum low + high nibble counts = popcount per byte */
    vpaddb  %ymm1, %ymm0, %ymm0                 /* ymm0 = popcount per byte */
    
    /* Horizontal sum within 64-bit lanes: sum 8 bytes per qword */
    vpaddq  .Lzero(%rip), %ymm0, %ymm2          /* ymm2 = zero for SAD trick */
    vpsadbw %ymm2, %ymm0, %ymm0                 /* ymm0 = popcount per 64-bit lane (4 lanes) */
    
    /* Store 4 x 64-bit results to counts */
    vmovdqu %ymm0, (%r13)
    addq    $32, %r13
    
    decq    %rax
    jne     .Lvector_loop

    /* Process remaining 1-3 elements with scalar popcnt */
    movq    %rbp, %rax
    andq    $3, %rax            /* n % 4 */
    testq   %rax, %rax
    je      .Ldone

.Lscalar_loop:
    movq    (%r12), %rdi
    popcnt  %rdi, %rdi
    movq    %rdi, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jne     .Lscalar_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

.align 32
.Lpopcnt_table:
    /* Popcount lookup table for 4-bit values (0-15), broadcast across 32 bytes */
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.align 32
.Lmask_low:
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f

.align 32
.Lzero:
    .zero 32

.size popcount, .-popcount
