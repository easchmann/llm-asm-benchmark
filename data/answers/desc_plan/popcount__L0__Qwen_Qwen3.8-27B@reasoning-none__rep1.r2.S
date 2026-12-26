# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .section .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14    # r14 = n (loop counter)
    movq    %rsi, %r12    # r12 = pointer to a
    movq    %rdx, %r13    # r13 = pointer to counts

    # Check if n is 0 (though problem says n >= 1, good practice)
    testq   %r14, %r14
    jz      .Ldone

    # Prepare masks for the popcount algorithm in YMM registers
    # We'll use ymm5-ymm11 for masks
    # m55 = 0x5555555555555555 repeated 4 times
    # m33 = 0x3333333333333333 repeated 4 times
    # m0f = 0x0f0f0f0f0f0f0f0f repeated 4 times
    # m16 = 0x0000ffff0000ffff repeated 4 times
    # m32 = 0x00000000ffffffff repeated 4 times
    # m48 = 0x000000000000ffff repeated 4 times
    # m8  = 0x00000000000000ff repeated 4 times

    # Load masks into YMM registers
    # Using vpmovzxbd won't work for 64-bit patterns easily, so we load 128-bit and broadcast
    movabs  $0x5555555555555555, %rax
    vmovdqa (%rax), %xmm5
    # Broadcast the 128-bit value to 256-bit
    # Actually, vmovdqa (%rax), %xmm5 loads from memory at rax which contains the constant? No, rax has the immediate value.
    # We need to store the constant to memory or use a different approach.
    # Better approach: Use vmovdqu with a memory location. But we don't have static data.
    # Alternative: Construct the 256-bit mask using insert.
    # movabs gives us 64 bits in rax.
    # We can move it to xmm, then duplicate.
    vmovdqu %rax, %xmm5    # Wait, vmovdqu from register? No, only to memory or from memory.
    # We must store to memory first or use a sequence of instructions.
    # Let's use vpmovzxbd? No, that expands bytes to dwords.
    
    # Let's use a simpler method: store the 64-bit constant to stack, then load.
    # Or better: use vpshufd or vinserti128 with a loaded xmm.
    # Since we can't easily load 64-bit immediate to xmm, let's store to stack.
    
    # Actually, the simplest way is to use .byte or a local data section, but we are in text.
    # Let's just store the constants to stack and load from there.
    
    pushq   %rax           # Save rax for later? No, we'll use stack space.
    # Let's just use the stack as temporary storage for masks.
    # We need 7 masks * 32 bytes = 224 bytes.
    # Let's allocate space for them on the stack.
    
    # Re-evaluate: We can use vpshufd to build the mask if we can get the 128-bit value.
    # How to get 0x5555555555555555 in an xmm?
    # We can use vpmovzxbd with a 128-bit memory load of bytes 0x55,0x55,...
    # But we don't have that in memory.
    
    # Let's just use the stack.
    # Save rax, r10, r11, r15 if needed? We already saved r12-r15, rbx.
    # We can use rax, r10, r11 for temp.
    
    # Let's store the 64-bit constant to a stack slot, then load 128-bit from it (reading the same value twice if we duplicate the stack entry).
    
    # Let's simplify: We will compute the masks on the fly or use a smaller number of masks.
    # Actually, we can use the fact that 0x5555... is a repeating pattern.
    # Let's just push the constants and load them.
    
    # To avoid complex mask loading, let's use a scalar approach for the tail and vector for main, but we still need masks for vector.
    
    # Let's try a different way to load masks:
    # movabs $0x5555555555555555, %rax
    # vmovdqa %rax, (%rsp)  # Store to stack
    # vmovdqa %rax, 8(%rsp) # Store again? No, we need 128-bit load.
    # If we store 64-bit at (%rsp) and 64-bit at 8(%rsp), then load 128-bit from (%rsp), we get the value in both halves? No, only the low 64 bits are set in the load if the memory contains that.
    
    # Correct way:
    # movabs $0x5555555555555555, %rax
    # vmovdqa %rax, 0(%rsp)
    # vmovdqa %rax, 8(%rsp)
    # vmovdqa 0(%rsp), %xmm5
    # vinserti128 $1, %xmm5, %xmm5, %ymm5
    
    # This works. Let's do it for all masks.
    # We need to allocate stack space. Let's use the red zone? No, we pushed 5 registers = 40 bytes.
    # Let's just use the stack above the pushed registers.
    
    # Let's restart the mask loading part properly.
    
    # First, let's pop the registers we pushed to get a clean stack, then push again with space?
    # No, let's just use the existing stack.
    
    # Let's use r15 to point to a stack area.
    # We already pushed rbx, r12, r13, r14, r15.
    # Let's use (%rsp) as the base for mask storage.
    
    # Store masks:
    # We will use 8 slots of 16 bytes each = 128 bytes.
    
    movabs  $0x5555555555555555, %rax
    vmovdqa %rax, 0(%rsp)
    vmovdqa %rax, 8(%rsp)
    vmovdqa 0(%rsp), %xmm5
    vinserti128 $1, %xmm5, %xmm5, %ymm5   # ymm5 = m55
    
    movabs  $0x3333333333333333, %rax
    vmovdqa %rax, 16(%rsp)
    vmovdqa %rax, 24(%rsp)
    vmovdqa 16(%rsp), %xmm6
    vinserti128 $1, %xmm6, %xmm6, %ymm6   # ymm6 = m33
    
    movabs  $0x0f0f0f0f0f0f0f0f, %rax
    vmovdqa %rax, 32(%rsp)
    vmovdqa %rax, 40(%rsp)
    vmovdqa 32(%rsp), %xmm7
    vinserti128 $1, %xmm7, %xmm7, %ymm7   # ymm7 = m0f

    movabs  $0x0000ffff0000ffff, %rax
    vmovdqa %rax, 48(%rsp)
    vmovdqa %rax, 56(%rsp)
    vmovdqa 48(%rsp), %xmm8
    vinserti128 $1, %xmm8, %xmm8, %ymm8   # ymm8 = m16

    movabs  $0x00000000ffffffff, %rax
    vmovdqa %rax, 64(%rsp)
    vmovdqa %rax, 72(%rsp)
    vmovdqa 64(%rsp), %xmm9
    vinserti128 $1, %xmm9, %xmm9, %ymm9   # ymm9 = m32

    movabs  $0x000000000000ffff, %rax
    vmovdqa %rax, 80(%rsp)
    vmovdqa %rax, 88(%rsp)
    vmovdqa 80(%rsp), %xmm10
    vinserti128 $1, %xmm10, %xmm10, %ymm10  # ymm10 = m48

    movabs  $0x00000000000000ff, %rax
    vmovdqa %rax, 96(%rsp)
    vmovdqa %rax, 104(%rsp)
    vmovdqa 96(%rsp), %xmm11
    vinserti128 $1, %xmm11, %xmm11, %ymm11  # ymm11 = m8

    # Main loop: process 4 elements at a time using AVX2 (256-bit, 4 x 64-bit)
.Lmain_loop:
    cmpq    $4, %r14
    jl      .Ltail_loop
    
    # Load 4 x 64-bit from r12
    vmovdqu (%r12), %ymm0
    
    # Popcount algorithm for 4 x 64-bit in ymm0
    # Step 1: c = c - ((c >> 1) & 0x5555...)
    vpsrlq  $1, %ymm0, %ymm1        # ymm1 = ymm0 >> 1
    vpand   %ymm5, %ymm1, %ymm1     # ymm1 = ymm1 & m55
    vpsubq  %ymm1, %ymm0, %ymm0     # ymm0 = ymm0 - ymm1
    
    # Step 2: c = (c & 0x3333...) + ((c >> 2) & 0x3333...)
    vpand   %ymm6, %ymm0, %ymm1     # ymm1 = ymm0 & m33
    vpsrlq  $2, %ymm0, %ymm2        # ymm2 = ymm0 >> 2
    vpand   %ymm6, %ymm2, %ymm2     # ymm2 = ymm2 & m33
    vpaddq  %ymm1, %ymm2, %ymm0     # ymm0 = ymm1 + ymm2
    
    # Step 3: c = (c + (c >> 4)) & 0x0f0f...
    vpsrlq  $4, %ymm0, %ymm1        # ymm1 = ymm0 >> 4
    vpaddq  %ymm0, %ymm1, %ymm0     # ymm0 = ymm0 + ymm1
    vpand   %ymm7, %ymm0, %ymm0     # ymm0 = ymm0 & m0f
    
    # Now, ymm0 has 16 nibbles per 64-bit lane, each with a 4-bit count.
    # We need to sum the 16 nibbles for each 64-bit lane.
    # We'll reduce the nibbles step by step.
    
    # Reduce 16 nibbles to 8 by summing pairs
    # c = (c & 0x0000ffff0000ffff) + ((c >> 16) & 0x0000ffff0000ffff)
    vpand   %ymm8, %ymm0, %ymm1
    vpsrlq  $16, %ymm0, %ymm2
    vpand   %ymm8, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0
    
    # Reduce 8 to 4 by summing pairs
    # c = (c & 0x00000000ffffffff) + ((c >> 32) & 0x00000000ffffffff)
    vpand   %ymm9, %ymm0, %ymm1
    vpsrlq  $32, %ymm0, %ymm2
    vpand   %ymm9, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0
    
    # Reduce 4 to 2 by summing pairs
    # c = (c & 0x000000000000ffff) + ((c >> 48) & 0x000000000000ffff)
    vpand   %ymm10, %ymm0, %ymm1
    vpsrlq  $48, %ymm0, %ymm2
    vpand   %ymm10, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0
    
    # Now, each 64-bit lane has the popcount in the low 16 bits (actually low 8 bits, but we'll mask to be safe)
    # Mask with 0x00000000000000ff to ensure only the low 8 bits are set
    vpand   %ymm11, %ymm0, %ymm0
    
    # Store 4 x 64-bit to r13
    vmovdqu %ymm0, (%r13)
    
    # Update pointers and counter
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jmp     .Lmain_loop

.Ltail_loop:
    testq   %r14, %r14
    jz      .Ldone
    
    # Process 1 element at a time
    movq    (%r12), %r8       # load 64-bit value
    
    # Scalar popcount for r8 using the same algorithm
    # Step 1: c = c - ((c >> 1) & 0x5555...)
    movq    %r8, %r9
    shrq    $1, %r9
    movabs  $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8
    
    # Step 2: c = (c & 0x3333...) + ((c >> 2) & 0x3333...)
    movabs  $0x3333333333333333, %r10
    andq    %r10, %r9
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %r9
    
    # Step 3: c = (c + (c >> 4)) & 0x0f0f...
    movq    %r9, %r8
    shrq    $4, %r8
    addq    %r9, %r8
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r9
    
    # Reduce 16 nibbles to 8 by summing pairs
    movabs  $0x0000ffff0000ffff, %r10
    andq    %r10, %r8
    movq    %r9, %r15
    shrq    $16, %r15
    andq    %r10, %r15
    addq    %r15, %r8
    movq    %r8, %r9
    
    # Reduce 8 to 4 by summing pairs
    movabs  $0x00000000ffffffff, %r10
    andq    %r10, %r8
    movq    %r9, %r15
    shrq    $32, %r15
    andq    %r10, %r15
    addq    %r15, %r8
    movq    %r8, %r9
    
    # Reduce 4 to 2 by summing pairs
    movabs  $0x000000000000ffff, %r10
    andq    %r10, %r8
    movq    %r9, %r15
    shrq    $48, %r15
    andq    %r10, %r15
    addq    %r15, %r8
    movq    %r8, %r9
    
    # Mask with 0x00000000000000ff to ensure only the low 8 bits are set
    movabs  $0x00000000000000ff, %r10
    andq    %r10, %r9
    
    # Store
    movq    %r9, (%r13)
    
    # Update
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %r14
    jmp     .Ltail_loop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
