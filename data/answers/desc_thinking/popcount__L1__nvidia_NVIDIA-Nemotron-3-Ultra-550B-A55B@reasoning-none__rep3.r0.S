.section .text
.globl popcount
.type popcount, @function

popcount:
    # Arguments per System V AMD64 ABI:
    # %rdi = long n (number of elements)
    # %rsi = const unsigned long *a (input array)
    # %rdx = long *counts (output array)
    # n >= 1, arrays do not overlap.

    # Prologue: save callee-saved registers we will use.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # %rbp = n (loop counter / length)
    movq    %rsi, %r12        # %r12 = pointer a
    movq    %rdx, %r13        # %r13 = pointer counts

    # Check for AVX2 support (CPUID leaf 7, subleaf 0, EBX bit 5)
    # This function is optimized for AVX2. If not available, we would ideally fall back,
    # but per requirements we assume a baseline supporting AVX2 or use the instructions directly.
    # We will use AVX2 (VPops instruction) for the main loop.

    # Constants for 8-bit parallel popcount (PSHUFB method)
    # Mask to isolate low 4 bits of each byte: 0x0F
    # Lookup table for popcount of 4-bit values (0..15):
    # 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    vmovdqa .Lpopcnt_lut(%rip), %ymm0     # Load LUT into YMM0 (broadcasted to all lanes)
    vpxor   %ymm1, %ymm1, %ymm1           # Zero YMM1 (accumulator for popcounts)

    # Check if n < 4 (process fewer than 4 elements)
    cmpq    $4, %rbp
    jl      .Ltail_loop_entry             # Jump to scalar tail if n < 4

.Lvector_loop:
    # Process 4 elements per iteration (256-bit load = 4 x 64-bit)
    vmovdqu (%r12), %ymm2                 # Load 4 x uint64 from a
    addq    $32, %r12                     # Advance a pointer by 32 bytes

    # Compute popcount for 32 bytes (4 x 64-bit) using PSHUFB method
    # Step 1: Isolate low nibbles and high nibbles
    vpand   .Lmask_0f(%rip), %ymm2, %ymm3     # %ymm3 = low nibbles
    vpsrlq  $4, %ymm2, %ymm4                  # %ymm4 = high nibbles (shift right 4)
    vpand   .Lmask_0f(%rip), %ymm4, %ymm4     # Mask high nibbles

    # Step 2: Lookup popcount for each nibble
    vpshufb %ymm3, %ymm0, %ymm3               # Popcount of low nibbles
    vpshufb %ymm4, %ymm0, %ymm4               # Popcount of high nibbles

    # Step 3: Sum pairs of nibbles (byte popcounts)
    vpaddb  %ymm4, %ymm3, %ymm3               # %ymm3 = popcount per byte (0..8)

    # Step 4: Accumulate byte counts into 64-bit counters
    # Use VPSADBW against zero to sum bytes into 64-bit words.
    # VPSADBW computes Sum of Absolute Differences of bytes.
    # Since inputs are unsigned and zero, SAD = sum of bytes.
    # Result: 4 x 64-bit sums (one per qword).
    vpsadbw %ymm1, %ymm3, %ymm3               # %ymm3 = 4 x 64-bit popcounts

    # Store results
    vmovdqu %ymm3, (%r13)                     # Store 4 x int64 to counts
    addq    $32, %r13                         # Advance counts pointer

    subq    $4, %rbp                          # Decrement n by 4
    cmpq    $4, %rbp
    jge     .Lvector_loop                     # Continue while n >= 4

.Ltail_loop_entry:
    # Scalar cleanup for remaining 0-3 elements
    testq   %rbp, %rbp
    je      .Ldone

.Lscalar_loop:
    # Process one element using hardware POPCNT instruction (SSE4.2 / standard x86-64)
    # Input: 64-bit value at (%r12)
    # Output: 64-bit count at (%r13)
    movq    (%r12), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    decq    %rbp
    jne     .Lscalar_loop

.Ldone:
    # Epilogue: restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
.Lpopcnt_lut:
    # 16-byte LUT repeated for 32-byte YMM register (AVX2 lane behavior)
    # Popcount for 4-bit values 0-15:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.align 16
.Lmask_0f:
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f

.size popcount, .-popcount
