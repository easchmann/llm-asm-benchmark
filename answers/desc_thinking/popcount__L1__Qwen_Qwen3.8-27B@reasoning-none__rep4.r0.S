.text
.globl popcount
.type popcount, @function

popcount:
    # args:
    # %rdi = n
    # %rsi = a
    # %rdx = counts
    
    test %rdi, %rdi
    je .Ldone
    
    # We'll process 4 elements at a time using AVX2 (256-bit = 4 x 64-bit).
    # For the tail (n % 4), process element by element.
    
    lea  (%rsi, %rdi, 8), %r9      # r9 = a + n*8 (end of a)
    
.Lmain_loop:
    # Process up to 4 elements if we have at least 4 remaining
    # We need at least 4 elements remaining: rsi + 32 <= r9  => rsi <= r9 - 32
    # But we also need at least 1. Let's check if we have at least 4.
    # r9 - rsi >= 32  means at least 4 elements.
    mov %rsi, %rcx
    add $31, %rcx
    cmp %r9, %rcx
    jb .Ltail        # if rsi + 31 < r9, i.e., less than 4 elements remain, go to tail
    
    # Process 4 elements at a time
    vpmovzxbq (%rsi), %ymm0         # load 8 bytes (1 u64), zero-extend to 64-bit lanes? 
    # Wait, vpmovzxbq loads 8 bytes and expands to 256 bits (4 x 64-bit). That's exactly 1 element.
    # I need to load 4 u64 = 32 bytes. Let me use vmovdqu or similar.
    
    # Let me reconsider. I'll load 32 bytes (4 x 64-bit) and process them.
    vmovdqu (%rsi), %ymm0            # load 32 bytes = 4 x 64-bit values
    
    # Compute popcount for each 64-bit element in the ymm register.
    # AVX2 has vpopcnt instruction? No, that's AVX-512.
    # We need to use the classic popcount sequence or use the PEXT/VPMOVSXBD approach.
    # Standard popcount using SWAR or the classic bit-manipulation approach.
    
    # Classic popcount for 64-bit:
    # x = x - ((x >> 1) & 0x5555555555555555)
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    # x = x + (x >> 8) + (x >> 16) + (x >> 32)
    # x &= 0x3F (for 64-bit, the result fits in 6 bits)
    
    # But we're working with ymm0 containing 4 independent 64-bit values.
    # We can do this in parallel using AVX2 integer instructions.
    
    vmovdqu %ymm0, %ymm1
    
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    # In AVX2: vpsrlvq or vpand with broadcast constant.
    # Create constant 0x5555555555555555 in all 4 64-bit lanes.
    
    # Let me use a simpler approach: process 2 elements at a time using YMM (2 x 128-bit) 
    # or just do it scalar for clarity, but that's slow.
    
    # Actually, let me use the standard SWAR popcount on YMM registers.
    # I'll need constants. Let me define them.
    
    # Actually, let me just do it element by element in the tail, and for the main loop,
    # let me use a 2-element wide approach or just 4 elements with the full popcount.
    
    # Let me use the standard 64-bit popcount sequence in SIMD:
    
    # Constant 0x5555555555555555
    vmovdqu .LC0, %ymm2              # 0x5555555555555555 in all lanes? No, .LC0 is 32 bytes.
    # I need to define constants. Let me put them in the data section.
    
    # Let me restart with a cleaner approach. I'll use a loop that processes 4 elements at a time
    # using the standard popcount algorithm applied to a YMM register.
    
    # Define constants in the data section below.
    
    # Load 4 u64 values
    vmovdqu (%rsi), %ymm0
    
    # ymm1 = ymm0 >> 1 (logical shift right by 1 bit, per 64-bit lane)
    vpsrlq $1, %ymm0, %ymm1
    # ymm1 = ymm1 & 0x5555555555555555
    vmovdqu .LC0, %ymm2
    vpand %ymm2, %ymm1, %ymm1
    # ymm0 = ymm0 - ymm1
    vpsubq %ymm1, %ymm0, %ymm0
    
    # ymm1 = ymm0 & 0x3333333333333333
    vmovdqu .LC1, %ymm2
    vpand %ymm2, %ymm0, %ymm1
    # ymm3 = ymm0 >> 2
    vpsrlq $2, %ymm0, %ymm3
    # ymm3 = ymm3 & 0x3333333333333333
    vpand %ymm2, %ymm3, %ymm3
    # ymm0 = ymm1 + ymm3
    vpaddd %ymm3, %ymm1, %ymm0
    
    # ymm1 = ymm0 >> 4
    vpsrlq $4, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm0 = ymm0 & 0x0F0F0F0F0F0F0F0F
    vmovdqu .LC2, %ymm2
    vpand %ymm2, %ymm0, %ymm0
    
    # ymm1 = ymm0 >> 8
    vpsrlq $8, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm1 = ymm0 >> 16
    vpsrlq $16, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    # ymm1 = ymm0 >> 32
    vpsrlq $32, %ymm0, %ymm1
    # ymm0 = ymm0 + ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    
    # Now ymm0 contains the popcount of each 64-bit element.
    # Store 4 x 64-bit results to counts.
    vmovdqu %ymm0, (%rdx)
    
    add $32, %rsi
    add $32, %rdx
    cmp %r9, %rsi
    je .Ldone
    jmp .Lmain_loop
    
.Ltail:
    # Process remaining elements one by one
.Ltail_loop:
    cmp %r9, %rsi
    je .Ldone
    
    movq (%rsi), %rax
    # popcount of %rax
    movq %rax, %rbx
    movq $1, %rcx
    shrq $1, %rbx
    andq $0x5555555555555555, %rbx
    subq %rbx, %rax
    
    movq %rax, %rbx
    andq $0x3333333333333333, %rbx
    shrq $2, %rax
    andq $0x3333333333333333, %rax
    addq %rax, %rbx
    
    movq %rbx, %rax
    shrq $4, %rax
    addq %rax, %rbx
    andq $0x0F0F0F0F0F0F0F0F, %rbx
    
    movq %rbx, %rax
    shrq $8, %rax
    addq %rax, %rbx
    shrq $16, %rax
    addq %rax, %rbx
    shrq $32, %rax
    addq %rax, %rbx
    andq $0x3F, %rbx
    
    movq %rbx, (%rdx)
    
    add $8, %rsi
    add $8, %rdx
    jmp .Ltail_loop
    
.Ldone:
    ret

.size popcount, .-popcount

.data
.align 32
.LC0:  # 0x5555555555555555 repeated 4 times (256 bits)
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.LC1:  # 0x3333333333333333 repeated 4 times
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.LC2:  # 0x0F0F0F0F0F0F0F0F repeated 4 times
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F

.section .note.GNU-stack,"",@progbits
