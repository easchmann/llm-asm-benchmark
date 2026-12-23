    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rdx = x (const double *)
    #   %rcx = y (double *)

    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone

    # Broadcast 'a' from %xmm0 to %ymm0
    # In AVX syntax: vpbroadcastsd src, dst
    # But the error suggests the assembler might be using a different syntax.
    # Let's use the explicit form: vpbroadcastsd (mem), reg or vpbroadcastsd reg, reg
    # Actually, the correct AT&T syntax for AVX is: vpbroadcastsd %xmm0, %ymm0
    # However, some older GAS versions or specific flags might require:
    # vpbroadcastsd %xmm0, %ymm0
    # Let's check the error: "no such instruction: `vpbroadcastsd %xmm0,%ymm0'"
    # This might be because we need to use the VEX-encoded form which is sometimes written as:
    # vpbroadcastsd %xmm0, %ymm0
    # Or perhaps we should use movddup which is SSE2 and works for broadcasting a scalar double?
    # movddup %xmm0, %xmm0 -> no, that doesn't broadcast.
    # Actually, movddup broadcasts the low 64 bits to the upper 64 bits.
    # So: movddup %xmm0, %xmm0 would set both doubles in xmm0 to 'a'.
    # Then we can use vmovddup to extend to ymm? No.
    # Let's try: vpbroadcastsd is indeed the correct AVX instruction.
    # The issue might be that we need to specify the operand size or use a different mnemonic.
    # Let's try: vpbroadcastsd %xmm0, %ymm0
    # If that fails, maybe we need to use: vpbroadcastsd (%rsp), %ymm0? No, it's a register.
    # Actually, in GAS, the syntax for vpbroadcastsd is: vpbroadcastsd src, dst
    # Where src can be a register or memory.
    # Let's try using movddup for the SSE part and then vmovddup? No.
    # Alternative: Use vmovsd to load a into ymm0? No, vmovsd loads a scalar.
    # Let's use vpbroadcastsd %xmm0, %ymm0 and assume the assembler is correct.
    # Wait, the error says "no such instruction". Maybe the assembler doesn't recognize vpbroadcastsd?
    # That would be strange for an AVX-capable assembler.
    # Let's try the SSE2 approach:
    # movddup %xmm0, %xmm1  # Now xmm1 has a in both lanes
    # vmovddup %xmm1, %ymm1 # No, vmovddup is for ymm from xmm? 
    # Actually, vmovddup can broadcast the low double of an xmm register to all lanes of a ymm register.
    # So: vmovddup %xmm0, %ymm0 would broadcast 'a' from xmm0 to all 4 lanes of ymm0.
    # Yes! vmovddup is the correct instruction for this.

    # Load 'a' into ymm0 using vmovddup
    vmovddup %xmm0, %ymm0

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
    # Multiply x by a: vmulpd %ymm0, %ymm1
    # In AT&T syntax: vmulpd src, dst -> dst = dst * src
    # So: vmulpd %ymm0, %ymm1 means ymm1 = ymm1 * ymm0
    vmulpd %ymm0, %ymm1
    # Add to y: vaddpd src, dst -> dst = dst + src
    # So: vaddpd %ymm1, %ymm2 means ymm2 = ymm2 + ymm1
    vaddpd %ymm1, %ymm2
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
    # n is in %rax, which is now < 8
    # Use %xmm1 for a*x[i], %xmm2 for y[i]
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    # Load x[i]
    movsd (%rdx), %xmm1
    # Multiply by a: mulsd %xmm0, %xmm1 -> xmm1 = xmm1 * xmm0
    mulsd %xmm0, %xmm1
    # Load y[i]
    movsd (%rcx), %xmm2
    # Add: addsd %xmm1, %xmm2 -> xmm2 = xmm2 + xmm1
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
