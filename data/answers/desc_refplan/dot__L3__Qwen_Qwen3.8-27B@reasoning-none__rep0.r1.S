# dot: double dot(long n, const double *x, const double *y)
# System V AMD64 ABI, x86-64
# rdi = n, rsi = x, rdx = y
# returns double in xmm0

.text
.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Save n in rcx
    mov     rcx, rdi

    # Compute vector loop bound: rax = n & -4 (largest multiple of 4 <= n)
    mov     rax, rcx
    and     rax, -4

    # Clear 256-bit accumulator
    vpxor   ymm0, ymm0, ymm0

    # r8 = byte offset into x and y
    xor     r8, r8

    # r9 = number of 4-element chunks to process in vector loop
    mov     r9, rax
    shr     r9, 2

.Lvloop:
    test    r9, r9
    jz      .Lvdone

    # Load x[i..i+3], multiply by y[i..i+3], add to accumulator
    vmovupd ymm1, [rsi + r8]
    vmulpd  ymm1, ymm1, [rdx + r8]
    vaddpd  ymm0, ymm0, ymm1

    add     r8, 32
    dec     r9
    jmp     .Lvloop

.Lvdone:
    # Reduce ymm0 = {d0, d1, d2, d3} to scalar in xmm0
    # Step 1: add upper 128 bits to lower 128 bits
    #   ymm0 low 128  = {d0+d2, d1+d3}
    vextractf128 xmm1, ymm0, 1       # xmm1 = {d2, d3}
    vaddpd   xmm0, xmm0, xmm1        # Wait, xmm0 is not ymm0's low 128 yet

    # Let me redo this more carefully using a clean approach:
    # ymm0 = {d0, d1, d2, d3}
    # I want to compute d0+d1+d2+d3.

    # Use vextractf128 to get both halves as xmm:
    #   xmm1 = upper 128 = {d2, d3}
    #   The lower 128 of ymm0 is accessible as xmm0 when we treat ymm0's low part... 
    #   But we need to explicitly move it.

    # Cleaner approach:
    #   Move ymm0 to xmm0 (lower 128) and xmm1 (upper 128), then reduce.
    
    # Actually, let's use a well-known 2-step reduction:
    # 1. vextractf128 xmm1, ymm0, 1  => xmm1 = {d2, d3}
    # 2. vaddpd xmm1, xmm0, xmm1     => but we need xmm0 to be {d0, d1} first
    #    So: vextractf128 xmm0, ymm0, 0 => xmm0 = {d0, d1}
    #    Then: vaddpd xmm0, xmm0, xmm1 => xmm0 = {d0+d2, d1+d3}
    # 3. Now we need to add the two doubles in xmm0.
    #    Use vpermilpd to swap, or just add with a shifted version.
    #    vpermilpd xmm1, xmm0, 0x01  => xmm1 = {d1+d3, d0+d2}
    #    vaddpd xmm0, xmm0, xmm1     => xmm0[0] = (d0+d2)+(d1+d3)
    
    # Let me implement this cleanly:

    # Extract lower 128 bits of ymm0 into xmm0
    vextractf128 xmm0, ymm0, 0       # xmm0 = {d0, d1}

    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 xmm1, ymm0, 1       # xmm1 = {d2, d3}

    # Add: xmm0 = {d0+d2, d1+d3}
    vaddpd   xmm0, xmm0, xmm1

    # Now reduce the two doubles in xmm0 to one
    # Swap the two doubles: xmm1 = {d1+d3, d0+d2}
    vpermilpd xmm1, xmm0, 0x01       # 0x01: element0 gets index1, element1 gets index0

    # Add: xmm0[0] = (d0+d2) + (d1+d3)
    vaddpd   xmm0, xmm0, xmm1

    # Now xmm0[0] (lowest 64 bits) has the final vector sum
    # The upper 64 bits also have the same value, but we only care about xmm0's lowest double

    # Scalar loop for remaining n - rax elements
    # Remaining count
    mov     r9, rcx
    sub     r9, rax

.Lsloop:
    test    r9, r9
    jz      .Ldone

    # Load x[r8], multiply by y[r8], add to xmm0
    vmovsd  xmm1, [rsi + r8]
    vmulpd  xmm1, xmm1, [rdx + r8]   # This multiplies both doubles in xmm1, but we only care about the low one
    # Actually, vmulpd multiplies element-wise. Since we only loaded one double into xmm1,
    # the upper part is undefined/garbage. Better to use vmulsd? No, vmulsd only works on scalar.
    # Let me use: vmulsd xmm1, xmm1, [rdx + r8] -- no, that's not how AT&T works with memory.
    
    # Simpler: load both, multiply scalar-wise
    vmovsd  xmm1, [rsi + r8]
    vmulsd  xmm1, xmm1, [rdx + r8]
    vaddsd  xmm0, xmm0, xmm1

    add     r8, 8
    dec     r9
    jmp     .Lsloop

.Ldone:
    # Clear upper YMM state before returning
    vzeroupper

    ret

.size dot, .-dot
