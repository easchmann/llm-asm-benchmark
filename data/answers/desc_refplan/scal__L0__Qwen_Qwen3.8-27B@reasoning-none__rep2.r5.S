    .text
    .globl scal
    .type scal, @function

scal:
    # System V AMD64: rdi=n, rsi=x, xmm0=a

    # Broadcast scalar a to all 4 lanes of ymm0
    # First, we need to broadcast within the lower 128 bits, then insert to upper
    vmovddup %xmm0, %xmm0       # broadcast within xmm0 (lanes 0,1 get a; lanes 2,3 get 0 or garbage)
    # Actually, vmovddup broadcasts lane 0 to lanes 1 and lane 2 to lanes 3
    # We want all 4 lanes to be a. Let's use a different approach.
    
    # Better approach:
    # Use vbroadcastsd to broadcast the scalar double to all 4 lanes of ymm0
    # But vbroadcastsd takes a memory operand, not a register.
    # Alternative: use vinsertf128 properly.
    
    # First, broadcast within the 128-bit lane:
    vmovddup %xmm0, %xmm0       # xmm0 now has [a, a, 0, 0] (lanes 0,1 = a; lanes 2,3 = 0)
    # Now we need to get a into lanes 2,3 as well.
    # Use vpermilpd to permute within 128-bit:
    vpermilpd $1, %xmm0, %ymm0  # This doesn't work as expected either.
    
    # Let me use a cleaner approach:
    # Store a to memory temporarily? No, we can't modify caller's memory.
    # Use a stack slot? No, let's use the correct instruction sequence.
    
    # Actually, the simplest way:
    # 1. vmovddup to get [a, a, x, x] in xmm0
    # 2. Use vinsertf128 to duplicate the lower 128 bits to upper 128 bits
    
    # Let me redo this properly:
    vmovddup %xmm0, %xmm0       # xmm0 = [a, a, 0, 0] (low 128 bits have a,a; high 128 bits unchanged)
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # Copy low 128 bits of xmm0 to high 128 bits of ymm0
    
    # Wait, that's not right either. vinsertf128 $1, src, dst: copies src[0:127] to dst[128:255]
    # After vmovddup, xmm0 has [a, a, ?, ?] where ? is the old high lane values.
    # We need all 4 lanes to be a.
    
    # Correct approach:
    # Step 1: vmovddup gives us [a, a, old_high1, old_high2] in xmm0
    # Step 2: We need to make high 128 bits also [a, a]
    # So: vpermilpd to shuffle within each 128-bit half won't help directly.
    
    # Let's use:
    # 1. vmovddup %xmm0, %xmm0  -> [a, a, junk, junk]
    # 2. Now use vinsertf128 to replace high 128 bits with low 128 bits
    # But vinsertf128 $1, %xmm0, %ymm0, %ymm0 would put [a,a,junk,junk] in high bits? No.
    
    # vinsertf128 imm8, xmm, ymm, ymm:
    # If imm8=0: dst[0:127] = src[0:127], dst[128:255] unchanged
    # If imm8=1: dst[128:255] = src[0:127], dst[0:127] unchanged
    
    # So after vmovddup, ymm0's low 128 = [a,a], high 128 = [old, old]
    # vinsertf128 $1, %xmm0, %ymm0, %ymm0 -> high 128 = xmm0[0:127] = [a,a]
    # That works!
    
    # Let me rewrite from scratch with correct instructions:
    
    # Broadcast a to all 4 lanes:
    vmovddup %xmm0, %xmm0           # xmm0 = [a, a, x, y] (low 64 = a, next 64 = a)
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # ymm0 = [a, a, a, a]
    
    # rax = n & ~3 (number of elements in vector part)
    movq %rdi, %rax
    andq $-4, %rax

    # i = 0
    xorq %rcx, %rcx

    # Vector part: 4 doubles per iteration
    # Only run if rax != 0 (i.e., n >= 4)
    testq %rax, %rax
    jz .Ltail_start

.Lvec_loop:
    # byte offset = 8 * rcx
    movq %rcx, %r8
    salq $3, %r8
    leaq (%rsi,%r8), %r9

    vmovupd (%r9), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)

    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvec_loop

.Ltail_start:
    # Scalar tail: process remaining elements from rcx to n-1
    cmpq %rdi, %rcx
    jge .Ldone

.Ltail_loop:
    movq %rcx, %r8
    salq $3, %r8
    leaq (%rsi,%r8), %r9

    movsd (%r9), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9)

    incq %rcx
    cmpq %rdi, %rcx
    jb .Ltail_loop

.Ldone:
    vzeroupper
    ret
