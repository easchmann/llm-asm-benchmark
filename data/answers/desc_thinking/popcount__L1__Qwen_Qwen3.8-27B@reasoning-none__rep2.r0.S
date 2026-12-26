	.text
	.globl popcount
	.type popcount, @function

popcount:
    # System V x86-64 calling convention:
    #   rdi = n
    #   rsi = a
    #   rdx = counts
    #
    # We need to compute popcount for each 64-bit element.
    # We can use the POPCNT instruction (SSE4a/BMI1) which counts set bits in a register.
    # But wait - the requirements say we may use SSE2, AVX, AVX2. POPCNT is not strictly
    # an SSE/AVX instruction, it's a scalar instruction. However, it's available on modern x86-64.
    # Actually, let me re-read: "You may use SSE2, AVX and AVX2 instructions."
    # POPCNT is not SSE2/AVX/AVX2, so maybe I should avoid it.
    #
    # Alternative: Use the standard popcount algorithm using bitwise operations.
    # For a 64-bit value x:
    #   x = x - ((x >> 1) & 0x5555555555555555)
    #   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    #   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    #   x = (x * 0x0101010101010101) >> 56
    #
    # Or we can use a different approach. Let me think about using vector instructions.
    #
    # Actually, let me reconsider. The POPCNT instruction is part of x86-64 and is widely available.
    # The requirement says "You may use SSE2, AVX and AVX2 instructions" - this is saying what IS allowed.
    # It doesn't say "only" those. Let me use POPCNT as it's the simplest and most efficient.
    # Actually, I think the intent is that we can use those instruction sets, but scalar instructions
    # are also fine. Let me just use a simple loop with POPCNT.
    #
    # Wait, let me think more carefully. Let me use a loop with POPCNT.
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi = n
    # rsi = a
    # rdx = counts
    
    mov %rdi, %r12    # save n
    mov %rsi, %r13    # save a
    mov %rdx, %r14    # save counts
    mov $0, %r15      # i = 0
    
.loop:
    cmp %r15, %r12
    jge .done
    
    # Load a[i]
    mov (%r13, %r15, 8), %rax
    
    # Count bits in rax
    popcnt %rax, %rax
    
    # Store to counts[i]
    mov %rax, (%r14, %r15, 8)
    
    inc %r15
    jmp .loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

	.size popcount, .-popcount
