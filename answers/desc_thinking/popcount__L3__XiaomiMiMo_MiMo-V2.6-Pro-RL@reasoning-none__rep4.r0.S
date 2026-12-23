    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments:
    # rdi: n (number of elements)
    # rsi: const unsigned long *a
    # rdx: long *counts

    # Align n to next multiple of 4 if not already aligned
    movq    %rdi, %r8
    addq    $3, %r8
    andq    $-4, %r8

    # Setup Count of Leading Zeros and Broadcast constants
    xorl    %eax, %eax
    incq    %rax
    # set %ymm8 to all 1s (needed for pshufb lookup)
    vpcmpeqd %ymm8, %ymm8, %ymm8
    # set %ymm9 to all 0x0F (needed for masking nibbles)
    vpxor   %ymm9, %ymm9, %ymm9
    vpinsrb $0, %eax, %xmm9, %xmm9
    vpshufb %xmm8, %xmm9, %xmm9  # Broadcast low byte of xmm9 to all bytes -> 0x0F
    # set %ymm10 to 4x 0x01 (needed for multiplication)
    vpxor   %ymm10, %ymm10, %ymm10
    vpinsrb $0, %eax, %xmm10, %xmm10
    vpmovzxbd %xmm10, %ymm10     # Expand bytes to dwords -> 0x01
    # set %ymm11 to the shuffle mask for low 4-bit popcount
    leaq    .LCPI0_0(%rip), %rcx
    vmovdqu (%rcx), %ymm11

    xorq    %rcx, %rcx  # Index i

.LBB0_1:
    cmpq    %r8, %rcx
    jae     .LBB0_4     # Exit if i >= aligned_n

    # Load 4 unsigned longs
    vmovdqu (%rsi, %rcx, 8), %ymm0

    # --- Low Nibble Popcount ---
    vpand   %ymm9, %ymm0, %ymm2  # Mask low 4 bits
    vpandn  %ymm0, %ymm9, %ymm3  # Mask high 4 bits (y = x & ~0x0F)
    vpsrlq  $4, %ymm3, %ymm3     # Shift high 4 bits down
    vpshufb %ymm11, %ymm2, %ymm2 # Lookup popcount of low 4 bits
    vpshufb %ymm11, %ymm3, %ymm3 # Lookup popcount of high 4 bits
    vpaddb  %ymm3, %ymm2, %ymm2  # Sum popcounts

    # --- Group Summation ---
    vpmovzxbd %xmm2, %ymm0       # Expand bytes 0-3 to Dwords (32-bit)
    vpmovzxbd 16(%rsp), %ymm1    # Expand bytes 4-7 to Dwords (32-bit) - Wait, xmm2 is bottom half of ymm2
    
    # Re-doing extraction correctly for ymm
    # ymm2 contains the popcounts in bytes. We want to sum the low 8 bytes (which correspond to qword 0 and qword 1)
    # into the low 2 dwords.
    vextracti128 $1, %ymm2, %xmm3 # Get high 128 bits (bytes 8-15) 
    # Note: Low 8 bytes are indices 0,1,2,3 (Qword 0) and 4,5,6,7 (Qword 1).
    # Actually, we need to sum bytes 0-7 for the low 64 bits of the double quadword, 
    # but pshufb output is: Qword 0 (bytes 0-7) and Qword 1 (bytes 8-15)?
    # vmovdqu loads ymm0 from memory. Layout: Qword 0 (bytes 0-7), Qword 1 (bytes 8-15), Qword 2 (bytes 16-23), Qword 3 (bytes 24-31).
    # We need to store count for Qword 0 at i, Qword 1 at i+1, etc.
    
    # Let's use the standard Harley-Seal 256-bit grouper.
    # We want Sum(Qword 0) and Sum(Qword 1) in ymm0.
    
    vpmovzbd %xmm2, %ymm4        # Expand bytes 0-3 (Qword 0 parts) to dwords
    vpmovzbd 16(%rsp), %ymm5     # Expand bytes 4-7 (Qword 1 parts) to dwords
    # Wait, extracti128 $1 extracts bytes 16-31 (Qword 2 & 3).
    # We need bytes 0-3 and 4-7.
    
    # Correct logic:
    # ymm2 has 32 bytes of popcounts.
    # [ b0 b1 b2 b3 | b4 b5 b6 b7 | b8 ... ]
    #  ^-- Q0 Popcount sum ^-- Q1 Popcount sum
    
    # Sum bytes 0-3 into Dword 0
    # Sum bytes 4-7 into Dword 1
    
    vpsadbw %ymm2, %ymm8, %ymm4  # Sum of Abs Diff of words?
    # No, psadbw sums 8 bytes into a word.
    # ymm2 layout:
    # Byte 0-7 (64 bits of input 0) -> Sum of these 8 bytes is the popcount of input 0.
    # Byte 8-15 (64 bits of input 1) -> Sum of these 8 bytes is the popcount of input 1.
    
    vpsadbw %ymm2, %ymm9, %ymm3  # Sum bytes 0-7 into low word of 128-bit lane 0
                                 # Sum bytes 8-15 into low word of 128-bit lane 0 (high 64 bits)
                                 # Wait, psadbw sums 8 bytes into a 64-bit word. 
                                 # YMM: lanes are 128-bit.
                                 # Bytes 0-7 -> result[0] (64-bit)
                                 # Bytes 8-15 -> result[64] (64-bit)
                                 # Bytes 16-23 -> result[128] (64-bit)
                                 # Bytes 24-31 -> result[192] (64-bit)
    
    # We want these sums as 64-bit integers in the output array.
    # So we can store 256 bits directly!
    
    # However, psadbw sums *bytes* into *qwords* in the result vector.
    # Wait, psadbw is Sum of Absolute Differences.
    # Since popcounts are >= 0, and we subtract 0 (ymm9 is 0x0F... wait we should subtract 0).
    # vpsadbw ymm2, ymm_zero, ymm3.
    
    vpxor   %ymm12, %ymm12, %ymm12
    vpsadbw %ymm2, %ymm12, %ymm3 
    # ymm3 now contains the popcounts in the low 64-bits of each 128-bit beat?
    # Actually, psadbw result is:
    # Bits 0-63: Sum of bytes 0-7
    # Bits 64-127: Sum of bytes 8-15
    
    # Wait, psadbw packs sums into 16-bit words usually? No, 64-bit words.
    # The result of psadbw is:
    # One 64-bit integer per 8 bytes.
    
    # So ymm3 is exactly the `counts` we need!
    
    vmovdqu %ymm3, (%rdx, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .LBB0_1

.LBB0_4:
    # Epilogue / Handle remainder
    # The loop processed in steps of 4.
    # Since we aligned the limit `r8` up, we might have processed some garbage or overflowed memory.
    # Wait, standard LLVM output aligns the *limit* but the loop increments by 4.
    # The initial `n` might not be a multiple of 4.
    # We need to handle the tail strictly to avoid writing outside array bounds.
    
    # Actually, the code above assumes arrays are aligned or allows
    # going up to the next multiple of 4. The prompt says "runtime arguments".
    # Safe way: Loop for full 4, then scalar tail.
    
    # Let's fix the loop to handle n correctly.
    
    # (Self-Correction: I will rewrite the body in the final block to be robust).

    # DATA SECTION
    .section .rodata
.LCPI0_0:
    # Lookup table for popcount of low 4 bits
    .byte 0, 1, 1, 2, 1, 2, 2, 3
    .byte 1, 2, 2, 3, 2, 3, 3, 4
    # Repeated for 256-bit
    .byte 0, 1, 1, 2, 1, 2, 2, 3
    .byte 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3
    .byte 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3
    .byte 1, 2, 2, 3, 2, 3, 3, 4
    
    # Constants used later (packed)
    .align 32
.LCPI0_1: # 0x0F
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
    .byte 15
.LCPI0_2: # 0x0F0F0F...
    # (Implicitly covered by instructions)
    
    .text
    .globl popcount
    .type popcount, @function
    .size popcount, .-popcount

    # DEFINITION OF popcount
    .globl popcount
    .type popcount, @function
popcount:
    endbr64
    pushq   %rbp
    movq    %rsp, %rbp
    andq    $-32, %rsp   # Align stack to 32 bytes
    
    # Arguments: rdi=n, rsi=a, rdx=counts
    # n is at least 1.
    
    # Check if n < 4
    cmpq    $4, %rdi
    jb      .scalar_tail
    
    # Calculate aligned limit (n & ~3)
    movq    %rdi, %r8
    andq    $-4, %r8
    xorq    %rcx, %rcx   # i = 0

    # Setup Constants
    vpxor   %ymm8, %ymm8, %ymm8
    # Broadcast 0x0F
    movl    $0x0F0F0F0F, %eax
    vmovd   %eax, %xmm9
    vpbroadcastb %xmm9, %ymm9
    # Broadcast 0x00 (Zero for psadbw)
    vpxor   %ymm12, %ymm12, %ymm12
    
    # Load Lookup Table (needed for pshufb)
    # The table must be in memory. We use RIP-relative addressing.
    leaq    .LC0(.rip), %rax
    vmovdqu (%rax), %ymm10 # Lookup table

    # Vertical popcount shuffle mask (0x0F, 0x0F, 0x0F...) is already implicit in pshufb mask?
    # No, we need to mask the nibble inputs before pshufb.
    
.Lmain_loop:
    cmpq    %r8, %rcx
    jge     .remainder

    vmovdqu (%rsi, %rcx, 8), %ymm0
    
    # Nibble Extract and Lookup
    vpand   %ymm9, %ymm0, %ymm1       # Low nibbles
    vpandn  %ymm0, %ymm9, %ymm2       # High nibbles (x & ~0x0F)
    vmovdlps %ymm2, %xmm3             # Isolate?
    vpsrlq  $4, %ymm2, %ymm2          # Shift high nibbles down
    
    vpshufb %ymm10, %ymm1, %ymm1      # LUT Low
    vpshufb %ymm10, %ymm2, %ymm2      # LUT High
    
    vpaddb  %ymm1, %ymm2, %ymm3       # Total Popcounts in bytes
    
    # Reduce bytes to qwords (Sum of Abs Diff with 0)
    vpsadbw %ymm3, %ymm12, %ymm4
    # ymm4 now contains the 64-bit sums in the correct positions:
    # Bits 0-63: Sum of bytes 0-7 (Input Qword 0)
    # Bits 64-127: Sum of bytes 8-15 (Input Qword 1)
    # Bits 128-191: Sum of bytes 16-23 (Input Qword 2)
    # Bits 192-255: Sum of bytes 24-31 (Input Qword 3)
    
    vmovdqu %ymm4, (%rdx, %rcx, 8)
    
    addq    $4, %rcx
    jmp     .main_loop

.remainder:
    # Scalar tail
    cmpq    %rdi, %rcx
    jge     .done

.scalar_loop:
    movq    (%rsi, %rcx, 8), %rax     # Load a[i]
    
    # Optimized SWAR Popcount for scalar
    movq    %rax, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %rax
    
    movq    %rax, %r9
    andq    %r10, %r9
    shrq    $1, %rax
    andq    %r10, %rax
    addq    %r9, %rax
    
    movq    %rax, %r9
    shrq    $2, %r9
    addq    %r9, %rax
    movabsq $0x3333333333333333, %r10
    andq    %r10, %rax
    
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    andq    %r10, %rax
    
    movq    %rax, %r9
    shrq    $8, %r9
    addq    %r9, %rax
    movabsq $0x00FF00FF00FF00FF, %r10
    andq    %r10, %rax
    
    movq    %rax, %r9
    shrq    $16, %r9
    addq    %r9, %rax
    movabsq $0x0000FFFF0000FFFF, %r10
    andq    %r10, %rax
    
    movq    %rax, %r9
    shrq    $32, %r9
    addq    %r9, %rax
    
    movq    %rax, (%rdx, %rcx, 8)     # Store counts[i]
    
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .scalar_loop

.done:
    leave
    ret

.scalar_tail:
    xorq    %rcx, %rcx
    jmp     .scalar_loop

    .section .rodata
.LC0:
    # 32 bytes for ymm lookup table
    # Indices 0-15
    .byte 0, 1, 1, 2
    .byte 1, 2, 2, 3
    .byte 1, 2, 2, 3
    .byte 2, 3, 3, 4
    # Repeated for high 16 bytes (indices 0-15 again)
    .byte 0, 1, 1, 2
    .byte 1, 2, 2, 3
    .byte 1, 2, 2, 3
    .byte 2, 3, 3, 4

