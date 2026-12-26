    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments:
    # rdi = long n
    # rsi = const unsigned long *a
    # rdx = long *counts

    # Using AVX2 to process 4 x 64-bit integers at a time (256-bit registers)
    
    # Constants in memory or registers
    # We will shuffle bytes based on the nibble (4 bits) count lookup table.

    # Setup constants
    # vpbroadcastb or vmovdqu from .rodata is possible, but loading via register is often as fast.
    
    # Check if n >= 4
    cmp $4, %rdi
    jl .Ltail_scalar

    # Constants for the lookup table pattern
    # Nibble popcounts: 0->0, 1->1, 2->1, 3->2, 4->1, 5->2, 6->2, 7->3
    # Sequence: 0, 1, 1, 2, 1, 2, 2, 3
    
    vmovdqa .Lconst_nibbles(%rip), %ymm8    # Lookup table (repeated 4 times to fill 32 bytes)
    
    vpxor %ymm13, %ymm13, %ymm13            # Zero accumulator/scratch
    vmovdqa .Lconst_low_mask(%rip), %ymm12  # 0x0F mask
    
    # Handle unaligned start to align the read of 'a'? 
    # Actually, if we just process 4 at a time, we handle the tail via scalar if n % 4 != 0.
    # But let's keep it simple: Process 4 wide loop, then tail.

.Lvector_loop:
    # Load 4 unsigned longs from a
    vmovdqu (%rsi), %ymm0
    
    # Copy for high nibbles
    vpsrlw $4, %ymm0, %ymm1 
    
    # Low nibbles
    vpand %ymm12, %ymm0, %ymm0 
    
    # High nibbles
    vpand %ymm12, %ymm1, %ymm1 
    
    # BOOM: PSHUFB index is the low 4 bits of the byte.
    # Since we only have 8 entries in the lookup table, we need the table repeated 4 times across the YMM width.
    vpshufb %ymm0, %ymm8, %ymm0
    vpshufb %ymm1, %ymm8, %ymm1
    
    # Horizontal add bytes in adjacent lanes to get 16-bit counts
    vpaddb %ymm1, %ymm0, %ymm0  # sum low+high nibbles (byte results)
    
    # Now we have byte counts. Each 64-bit element is 8 bytes.
    # We need to reduce 8 bytes to 1 qword per 64-bit element.
    
    # Sequence for reduction:
    # 1. 8-byte sum using PSADBW against 0.
    # PSADBW sums 8 bytes in 64-bit lanes and returns result in 64-bit lane.
    
    vpshufb .Lconst_shuffle_sum(%rip), %ymm0, %ymm1
    vpaddb %ymm1, %ymm0, %ymm0
    vpshufb .Lconst_shuffle_sum_2(%rip), %ymm1, %ymm1
    vpaddb %ymm1, %ymm0, %ymm0
    
    # Actually, PSADBW is easier.
    vpsadbw %ymm13, %ymm0, %ymm2 # ymm2 has 4x 64-bit sums of 8 bytes (actually sums of the byte counts)
    
    # Store 4 counts
    vmovdqu %ymm2, (%rdx)
    
    # Advance pointers and counter
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    
    cmp $4, %rdi
    jge .Lvector_loop

.Ltail_scalar:
    cmp $0, %rdi
    je .Ldone
    
.Lscalar_loop:
    movq (%rsi), %rax
    
    # Standard popcount without intrinsics (Knuth)
    # count = (v & 0x5555...) + ((v >> 1) & 0x5555...)
    # count = (count & 0x3333...) + ((count >> 2) & 0x3333...)
    # ...
    
    # Let's use the standard x86-64 software popcount sequence
    
    movq %rax, %rcx
    shr $1, %rcx
    movabs $0x5555555555555555, %r8
    and %r8, %rcx
    sub %rcx, %rax
    
    movq %rax, %rcx
    movabs $0x3333333333333333, %r8
    and %r8, %rcx
    shr $2, %rax
    and %r8, %rax
    add %rcx, %rax
    
    movq %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
    and %r8, %rax
    
    movabs $0x0101010101010101, %r8
    imul %r8, %rax
    shr $56, %rax
    
    movq %rax, (%rdx)
    
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lconst_nibbles:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 0, 1, 1, 2, 1, 2, 2, 3
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 0, 1, 1, 2, 1, 2, 2, 3

.Lconst_low_mask:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F

.Lconst_shuffle_sum:
    # Not actually used in the final logic, simplified to PSADBW
    .zero 32
.Lconst_shuffle_sum_2:
    .zero 32
