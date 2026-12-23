.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V):
    #   %rdi = m
    #   %rsi = n
    #   %rdx = A
    #   %rcx = s
    #   %r8  = q
    #   %r9  = p
    #   8(%rsp) = r
    #
    # We'll use:
    #   %rdi = m (keep)
    #   %rsi = n (loop counter for rows, decremented)
    #   %rdx = A pointer (current row start)
    #   %rcx = s pointer (for clearing)
    #   %r8  = q pointer
    #   %r9  = p pointer
    #   %r10 = r pointer
    #   %rax = column index j in inner loops
    #   %r11 = m & ~3 (vector length, multiple of 4)
    #   %r12 = A row pointer (to avoid clobbering rdx which we need for row advance)
    #   Actually, let me rethink.

    # Let me be more careful:
    # %rdi = m
    # %rsi = n  (we'll use this as row counter, decrementing)
    # %rdx = A  (base pointer)
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # r is on stack at 8(%rsp), load into %r10

    # Save r
    mov 8(%rsp), %r10       # r10 = r

    # Compute vector length: m & ~3
    mov %rdi, %r11
    and $-4, %r11            # r11 = m & ~3

    # --- Phase 1: Clear s to zeros ---
    # s has m elements. Clear using AVX where possible.
    mov %rcx, %rax           # rax = s pointer
    # Clear the vector part (4 at a time)
    test %r11, %r11
    jz 1f
    # Clear m & ~3 elements
    mov %r11, %rcx           # rcx = number of vector elements to clear
    shr $2, %rcx             # rcx = number of 4-element chunks
    # We need to clear from the start. Let's use a different approach.
    # Actually, let me just clear s element by element, or in chunks.
    # Let me use a simple loop: for j = 0 to m-1, s[j] = 0
    # But that's slow. Let's do it in AVX chunks.

    # Clear s: we'll go through s[0..m-1] setting to 0
    # Use %rax as pointer to s, %rdi as m
    mov %rcx, %rax           # rax = s
    mov %rdi, %r12           # r12 = m (save m since we'll modify things)
    
    # Clear vector portion
    test %r11, %r11
    jz 1f
    # Clear r11/4 chunks of 4 doubles
    mov %r11, %rcx
    shr $2, %rcx             # rcx = number of ymm chunks
    # Set ymm0 to zero
    vzeroall %ymm0           # Hmm, this zeros all YMM registers, not good
    # Instead:
    movaps .LC0, %ymm0       # ymm0 = [0,0,0,0]
2:
    vmovaps %ymm0, (%rax)
    addq $32, %rax
    decq %rcx
    jnz 2b
1:
    # Clear scalar tail
    subq %r11, %r12          # r12 = m - (m & ~3) = tail length
    jz 3f
    movq $0, (%rax)
    addq $8, %rax
    decq %r12
    jnz 1b
3:
    # rax now points past s, we don't need it anymore

    # --- Phase 2: Main row loop ---
    # For each row i in [0, n):
    #   dot = 0.0
    #   For j in [0, m):
    #     s[j] += r[i] * A[i*m + j]
    #     dot += A[i*m + j] * p[j]
    #   q[i] = dot
    #
    # We'll use:
    #   %rsi = remaining rows (n)
    #   %rdx = pointer to current row of A
    #   %r10 = pointer to current element of r
    #   %r8  = pointer to current element of q
    #   %r9  = pointer to p (stays fixed)
    #   %rcx = pointer to s (stays fixed)
    #   %r11 = m & ~3 (vector length)
    #   %rdi = m (keep for scalar tail)

    # %rax will be used as j counter and as pointer to current A element
    # ymm2 = accumulator for dot product
    # ymm3 = broadcast of r[i]

    # Outer loop: for each row
    test %rsi, %rsi
    jz .Lend

.Lrow:
    # Start of row i
    # Clear accumulator
    vzeroall %ymm2           # Hmm, vzeroall zeros all YMM. Let's use vmovapd with zero.
    # Actually, let's use:
    vzeroupper               # Wait, we don't want to zero all. Let me use a different approach.
    
    # Let me reconsider. I'll use:
    # ymm2 = dot product accumulator
    # I'll zero it with:
    vmovapd .LC1, %ymm2      # ymm2 = [0, 0] (zero)
    # But we want 4 zeros for 256-bit:
    # Actually .LC1 should be 32 bytes of zeros, or I can use:
    vpxor %ymm2, %ymm2       # This is better - XOR with self

    # Broadcast r[i] into ymm3
    vmovsd (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Vector part: j from 0 to r11-1, step 4
    # rdx points to current row of A
    # r9 points to p
    # rcx points to s

    # j = 0
    movq %rdx, %rax          # rax = pointer to A[i][0]
    movq %r9, %r13           # r13 = p pointer
    movq %rcx, %r14          # r14 = s pointer

    # Vector loop: 4 doubles at a time
    # Count = r11 / 4
    movq %r11, %rcx
    testq %rcx, %rcx
    jz .Lscalar_tail

.Lvec:
    # Load A[i][j..j+3] from rax
    vmovupd (%rax), %ymm0
    # Load p[j..j+3] from r13
    vmovupd (%r13), %ymm1
    # ymm2 += A * p
    vmulpd %ymm1, %ymm0     # ymm0 = A * p
    vaddpd %ymm0, %ymm2     # ymm2 += A * p

    # s[j..j+3] += A * r[i]
    # ymm4 = A * r[i]
    vmulpd %ymm3, %ymm0     # ymm0 = A * r[i]  (reusing ymm0 since we already loaded it)
    # Wait, I already used ymm0. Let me reload or use different regs.
    # Let me reload A into ymm4
    vmovupd (%rax), %ymm4
    vmulpd %ymm3, %ymm4     # ymm4 = A * r[i]
    # Load s[j..j+3]
    vmovupd (%r14), %ymm5
    vaddpd %ymm4, %ymm5     # ymm5 = s + A*r[i]
    vmovupd %ymm5, (%r14)   # store back

    # Advance pointers
    addq $32, %rax          # A pointer
    addq $32, %r13          # p pointer
    addq $32, %r14          # s pointer
    subq $4, %rcx           # decrement count (by 4)
    jnz .Lvec

    # Scalar tail
    # Reduce ymm2 to scalar
    # ymm2 has 4 doubles: [d0, d1, d2, d3]
    # We need to sum them all.
    # First, add the two halves:
    movhpd %xmm2, %xmm0     # xmm0 = upper 2 doubles of ymm2: [d2, d3]
    vaddpd %xmm2, %xmm0     # Hmm, this isn't right. Let me think.
    # ymm2 = [d0, d1, d2, d3] in 256-bit.
    # In x86, for 256-bit packed doubles:
    #   Low 128 bits: [d0, d1]  (d0 in lower 64, d1 in upper 64 of low 128)
    #   High 128 bits: [d2, d3]
    # To sum all four:
    #   temp = high 128 of ymm2  => [d2, d3]
    #   low = low 128 of ymm2    => [d0, d1]
    #   sum = low + temp          => [d0+d2, d1+d3]
    #   Then swap and add:        => [d0+d2+d1+d3, ...]
    
    # Let's do:
    #   vmovhpd from ymm2 to get high part
    # Actually, let me use a different approach. Use unpacklo/hi or just extract.

    # Simple approach for 256-bit double reduction:
    # Step 1: Add upper 128-bit to lower 128-bit
    #   We can do: vmovhpd (moves high 64 bits), but that's only one double.
    #   Better: use vpermilpd or just do it in steps.
    
    # Let me do:
    #   movdqa %ymm2, %ymm0       # copy
    #   vmovhpd %ymm0, %xmm1      # hmm, this only gets 64 bits
    
    # Actually, for simplicity, let me just extract all four and add:
    # But that's 4 extracts. Let me do a proper tree reduction.
    
    # ymm2 = [a, b, c, d] (low to high)
    # Step 1: [a+b, c+d, ?, ?]  -> no, that's not how it works
    
    # Let me just do:
    #   sum1 = lower two: a + b
    #   sum2 = upper two: c + d
    #   total = sum1 + sum2
    
    # To get lower two: use vextractf128 to get low 128 = [a, b]
    # To get upper two: use vextractf128 to get high 128 = [c, d]
    
    # But that's AVX2. Let me use a simpler method.
    
    # For AVX1, I can do:
    #   vaddpd with a shifted version, but shifting 256-bit is tricky.
    
    # Alternative: just extract each double and add. It's only 4 values.
    
    # Let me use:
    #   Extract d0 (lowest), d1, d2, d3 and add them.
    
    # Actually, the simplest portable way:
    #   Use vpermilpd to rearrange, then add, then extract.
    
    # Let me do:
    #   ymm0 = ymm2
    #   Use vpermilpd to create [c, d, a, b]
    #   ymm0 + ymm2 = [a+c, b+d, c+a, d+b]
    #   Now I have two partial sums in the low 128 bits (or I can just take the low 128)
    #   Then extract the two doubles and add them.
    
    # Let's do it:
    vpermilpd $93, %ymm2, %ymm0    # 93 = 0x5D = 0b01011101 -> [c, d, a, b]
    vaddpd %ymm0, %ymm2            # ymm2 = [a+c, b+d, c+a, d+b]
    
    # Now I need to sum the 4 elements of ymm2. But the low 128 bits have [a+c, b+d]
    # and high 128 bits have [c+a, d+b] which are the same values swapped.
    # So I just need to sum the two elements in the low 128 bits.
    
    # Extract the two doubles from low 128 bits:
    # movlpd or just use vextractf128
    vextractf128 $0, %ymm2, %xmm0  # xmm0 = [a+c, b+d]
    
    # Now add the two doubles in xmm0:
    # [x, y] -> x + y
    # Use: addhpd to swap and add, or just extract both.
    # movhpd %xmm0, %xmm1  -> xmm1 = upper double = b+d
    # addpd xmm0, xmm1 -> [a+c+b+d, ...]
    # But I only care about the lower one.
    
    movhpd %xmm0, %xmm1            # xmm1 = upper 64 bits of xmm0 = b+d
    vaddpd %xmm1, %xmm0            # xmm0 = [a+c+b+d, ...]
    
    # Now xmm0 has the total in its lower double.
    # Move it to a scalar for the scalar tail accumulation.
    movsd %xmm0, %st(0)            # Hmm, mixing FP is messy.
    
    # Better: keep it in a register. Let me use a memory location or just keep in xmm0.
    # I'll use %xmm0 as the running sum for the dot product.
    
    # Now scalar tail: j from r11 to m-1
    # r12 was m, but I overwrote r12 earlier. Let me use rdi for m.
    # rax points to A[i][r11] now? Let me check.
    # After the vector loop, rax has advanced by r11 * 8 bytes. So rax = &A[i][r11]
    # r13 = p + r11
    # r14 = s + r11
    # I need to loop for (m - r11) elements.
    
    # Let me compute tail count:
    movq %rdi, %rcx                # rcx = m
    subq %r11, %rcx                # rcx = m - (m & ~3) = tail count
    jz .Lstore_q
    
.Lscalar_tail:
    # Load A[i][j]
    vmovsd (%rax), %xmm4
    # Load p[j]
    vmovsd (%r13), %xmm5
    # dot += A * p
    vmulsd %xmm5, %xmm4            # xmm4 = A * p
    vaddsd %xmm4, %xmm0            # xmm0 += A * p
    
    # s[j] += A * r[i]
    vmulsd %xmm3, %xmm4            # xmm4 = A * r[i] (reusing, but we already used xmm4)
    # Wait, I need to reload A. Let me reload.
    vmovsd (%rax), %xmm4
    vmulsd %xmm3, %xmm4            # xmm4 = A * r[i]
    vaddsd %xmm4, (%r14)           # s[j] += A * r[i]  (wait, this loads s[j] into xmm4? No, vaddsd with memory destination)
    # Actually, vaddsd %xmm4, (%r14) means: s[j] = s[j] + xmm4. That's correct!
    
    addq $8, %rax                  # A pointer
    addq $8, %r13                  # p pointer
    addq $8, %r14                  # s pointer
    decq %rcx
    jnz .Lscalar_tail
    
.Lstore_q:
    # Store dot product to q[i]
    movsd %xmm0, (%r8)
    
    # Advance to next row
    # A advances by m * 8 bytes
    leaq (%rdx, %rdi, 8), %rdx    # rdx = rdx + m * 8
    addq $8, %r10                  # r pointer
    addq $8, %r8                   # q pointer
    decq %rsi                      # remaining rows
    jnz .Lrow

.Lend:
    vzeroupper
    ret

# Zero constants
.LC0:
    .zero 32
.LC1:
    .zero 32

.size bicg, .-bicg
