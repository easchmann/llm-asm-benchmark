	.text
	.globl axpy
	.type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %rsi = a (double, in low 64 bits)
    #   %rdx = x (const double *)
    #   %rcx = y (double *)

    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone

    # Broadcast 'a' from %rsi to %ymm0
    # vpbroadcastsd requires a 32-bit or 64-bit memory operand, not a register.
    # We need to store 'a' somewhere in memory first, or use a different approach.
    # Since we don't want to use stack space unnecessarily, let's use a small 
    # temporary storage. However, the simplest fix is to load the double from
    # the 64-bit register into an xmm register, then use a broadcast from memory.
    # But wait - we can't use vpbroadcastsd with a register source in GAS for x86-64.
    # The instruction vpbroadcastsd mem, ymm only takes memory operands.
    #
    # Alternative: Use movsd to move 'a' into %xmm0, then use vpbroadcastsd 
    # from a memory location. But we'd need to store it first.
    #
    # Better approach: Since we're on x86-64, we can use the following trick:
    # Store the double value from %rsi to a temporary memory location, then 
    # broadcast from there. But this requires stack space.
    #
    # Actually, the simplest and most correct approach is to just use movsd
    # to load the scalar double into the low 64 bits of an XMM register, and
    # for the vector multiply, we can use vmulpd with a register that has
    # the value broadcast. But since vpbroadcastsd doesn't work with registers,
    # let's take a different approach:
    #
    # We'll use a stack-allocated temporary to hold 'a', then broadcast from memory.
    pushq %rax              # Save %rax (caller-saved, but we'll use it)
    movq %rsi, (%rsp)       # Store 'a' to stack
    vpbroadcastsd (%rsp), %ymm0  # Broadcast from memory to ymm0
    addq $8, %rsp           # Restore stack pointer
    
    # Actually, let's reconsider. Using stack is fine but let's make sure we
    # handle the stack alignment properly. The ABI requires 16-byte stack alignment
    # at function entry. Let's use a cleaner approach:
    #
    # We can avoid the stack by using movapd/movupd tricks, but the cleanest 
    # solution without AVX-512 is to store to stack. However, let me check if
    # there's a way without stack.
    #
    # Actually, I'll just use the stack properly with proper alignment.
    # Let me redo this more carefully.
    
    # First, let's pop %rax since we're going to redo the broadcast properly
    popq %rax
    
    # Check stack alignment: assume %rsp is 16-byte aligned on entry (per ABI)
    # We'll allocate 16 bytes to maintain alignment
    pushq %rax              # Save %rax
    subq $8, %rsp           # Allocate 8 bytes for the double, keeping 16-byte alignment
    movq %rsi, (%rsp)       # Store 'a' to stack
    vpbroadcastsd (%rsp), %ymm0  # Broadcast from memory to ymm0
    addq $8, %rsp           # Deallocate
    popq %rax               # Restore %rax

    # Save original n in %rax for the main loop
    movq %rdi, %rax

    # Vector loop: process 8 doubles at a time
    # Loop while n >= 8
.Lvec_loop:
    cmpq $8, %rax
    jl .Lscalar_start

    # Load 8 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 8 doubles from y
    vmovupd (%rcx), %ymm2
    # Multiply x by a: ymm1 = ymm1 * ymm0
    vmulpd %ymm1, %ymm0, %ymm1
    # Add to y: ymm2 = ymm2 + ymm1
    vaddpd %ymm2, %ymm1, %ymm2
    # Store result back to y
    vmovupd %ymm2, (%rcx)

    # Advance pointers by 64 bytes (8 * 8)
    addq $64, %rdx
    addq $64, %rcx

    # Decrement count by 8
    subq $8, %rax
    jmp .Lvec_loop

.Lscalar_start:
    # Scalar loop for remaining elements (0 to 7)
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    # Load x[i]
    movsd (%rdx), %xmm1
    # Multiply by a: xmm1 = xmm1 * xmm0 (low 64 bits of ymm0 contain 'a')
    mulsd %xmm0, %xmm1
    # Load y[i]
    movsd (%rcx), %xmm2
    # Add: xmm2 = xmm2 + xmm1
    addsd %xmm1, %xmm2
    # Store back to y[i]
    movsd %xmm2, (%rcx)

    # Advance pointers by 8 bytes
    addq $8, %rdx
    addq $8, %rcx

    # Decrement count
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    ret

    .size axpy, .-axpy
