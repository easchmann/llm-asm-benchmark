    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0 (low 64 bits)

    # Check if n < 4, if so, do scalar only
    cmpq $4, %rdi
    jl .Lscalar_only

    # Vector part: process 4 doubles at a time
    # rax = n & ~3 (largest multiple of 4 <= n)
    andq $-4, %rdi, %rax

    # Zero ymm0
    vpxor %ymm0, %ymm0, %ymm0

    # Loop: vector iteration
    # %rcx = current index i
    # %rax = limit (multiple of 4)
    # %rsi = base pointer x
    xorq %rcx, %rcx         # i = 0

.Lvec_loop:
    # Load 4 doubles (32 bytes) from x + 8*i
    vmovupd 8*(%rcx,%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvec_loop

    # Reduce the 4 lanes of ymm0 into the low lane of xmm0
    # ymm0 = [y0, y1, y2, y3]
    # Extract upper 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Add upper half to lower half: xmm0 = [y0+y2, y1+y3]
    vaddpd %xmm1, %xmm0, %xmm0

    # Now we need to add the two 64-bit doubles in xmm0
    # xmm0 = [s0, s1] where s0 = y0+y2, s1 = y1+y3
    # We want xmm0[0:63] = s0 + s1
    # Use unpckhpd or movhlpd. movhlpd doesn't exist in AT&T as such?
    # Actually, the instruction is `movhlpd` but in AT&T it might be spelled differently.
    # Let's use `unpckhpd` or a shuffle.
    # Better: use `vpermilpd` or just use `vaddpd` with a shuffle.
    # Standard trick: shufpd xmm0, xmm0, 1 -> gives [s1, s0, ...]
    # Then add.
    # shufpd with mask 1: [1, 0, 1, 0] -> selects s1 from src, s0 from src
    # So shufpd %xmm0, %xmm0, 1 gives [s1, s0, ?, ?] in the lower 128 bits? 
    # Wait, shufpd xmm1, xmm0, imm8:
    # Result[i] = select from src based on imm8 bits.
    # imm8 = 1 = 0b0001:
    # bit0-1: 01 -> select element 1 from dest (xmm0) -> s1
    # bit2-3: 00 -> select element 0 from src (xmm0) -> s0
    # So result = [s1, s0, ...]
    # Then vaddpd %xmm0, %xmm1, %xmm0? No.
    # Let's do:
    # mov %xmm0, %xmm1
    # shufpd $1, %xmm0, %xmm1  # xmm1 = [s1, s0, ...]
    # vaddpd %xmm1, %xmm0, %xmm0 # xmm0 = [s0+s1, s1+s0, ...]
    # This works.

    movdqa %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Now xmm0 has the sum of the first (n & ~3) elements.
    # Continue with scalar loop for remaining elements.
    # Current index is in rcx (which is now equal to rax, a multiple of 4)

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Lsqrt

    vmovsd 8*(%rcx,%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    jmp .Lscalar_loop

.Lscalar_only:
    # Zero xmm0
    vpxor %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx

.Lscalar_only_loop:
    cmpq %rdi, %rcx
    jge .Lsqrt

    vmovsd 8*(%rcx,%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    jmp .Lscalar_only_loop

.Lsqrt:
    # Take square root of xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
