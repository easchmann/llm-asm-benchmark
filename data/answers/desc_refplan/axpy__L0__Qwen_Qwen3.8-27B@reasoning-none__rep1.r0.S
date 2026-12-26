    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # We need to save rsi and rdx (pointers) and work with registers
    # Let's use:
    #   rdi = n (original)
    #   rsi = x pointer
    #   rdx = y pointer
    #   rcx = current index
    #   rax = n rounded down to multiple of 4
    #   ymm0 = broadcast of a
    #   ymm1 = temporary

    # We need to preserve rsi, rdx, and rdi? No, they are caller-saved in System V for leaf... wait
    # Actually, in System V ABI:
    #   rcx, rdx, rsi, rdi, r8-r11 are caller-saved
    #   rbx, rbp, r12-r15 are callee-saved
    #   xmm0-xmm7 are caller-saved, xmm8-xmm15 are callee-saved
    # Since this is a leaf function that doesn't call others, we don't need to save callee-saved regs.
    # But we DO need to be careful: we can freely use rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm7.
    # The inputs are in rdi, rsi, rdx, xmm0. We'll use these directly.

    # Compute n & -4 for vector loop end
    mov     rax, rdi
    and     rax, -4

    # Broadcast a to all lanes of ymm0
    # a is in xmm0 (low 64 bits). We can use vpbroadcastq or vmovddup or just vinsertf128.
    # Actually, the simplest: vpbroadcastq ymm0, qword ptr [rip+...]? No, a is in register.
    # We can do: vpermilpd or just move from xmm0 to ymm0 low and duplicate.
    # Better: vmovddup or vinsertf128.
    # Actually: vpbroadcastq ymm0, xmm0 won't work directly in AVX. Let's use:
    #   vmovapd ymm0, xmm0  -- no, that's not right.
    # Let's just:
    #   vzeroupper
    #   vmovddup ymm0, xmm0   # This duplicates the low 128-bit to both 128-bit halves
    # Actually vmovddup takes memory. For register, we can do:
    #   vinsertf128 ymm0, ymm0, xmm0, 1  after loading low part
    # Simpler approach: 
    #   vmovsd  ymm0, xmm0   -- no
    # Let's use:
    #   vpermilpd  ymm0, xmm0, 0x0   # Not quite
    # Actually the cleanest:
    #   vmovddup  ymm0, [mem] -- but a is in register
    # For register to ymm broadcast:
    #   vextractf128 xmm1, xmm0, 0   -- no, xmm0 is already 128-bit
    # Let me think: xmm0 contains 'a' in low 64 bits. We want ymm0 to have 'a' in all 4 lanes.
    # Option 1: 
    #   vmovapd  ymm0, [rsp+...]  -- no
    # Option 2: Use vpbroadcastq with a temporary. But we don't want stack.
    # Option 3: 
    #   vinsertf128  ymm1, ymm1, xmm0, 0  # ymm1 low = xmm0 (which is 'a' in low 64 bits, but xmm0 as 128-bit has a in low 64 and garbage/zeros in high 64)
    # Wait, xmm0 has 'a' in the low 64-bit lane. The high 64-bit lane of xmm0 is unspecified/zero.
    # So if we do vmovddup on a memory location, that's clean. But for register:
    # Let's do:
    #   vextractf128  xmm1, xmm0, 0    # xmm1 = low 128 bits of xmm0 = [a, ???]
    #   vmovddup      ymm0, xmm1       # This would broadcast the two doubles in xmm1 to 4 lanes, but we only want 'a' in all 4.
    # This won't work cleanly if the high 64 bits of xmm0 are not 'a'.

    # Better approach: The caller puts 'a' in xmm0. In System V, scalar doubles in xmm0 mean only the low 64 bits are valid.
    # So let's just:
    #   vmovq       ymm0, xmm0     # ymm0 low 64 bits = a, rest zero/undefined
    #   vpermilpd   ymm1, ymm0, 0x00  # Not helpful
    # Let's use a simpler method: store to a temporary and reload? No.
    # Actually, the standard way:
    #   vpbroadcastq ymm0, xmm0    -- This IS valid AVX instruction! It broadcasts the 64-bit value in xmm0 to all 4 lanes of ymm0.
    # Let's check: vpbroadcastq ymm, xmm -- yes, this broadcasts the 64-bit operand to all four 64-bit lanes.

    vpbroadcastq  ymm0, xmm0

    # Now ymm0 has 'a' in all 4 lanes.

    # Vector loop: process 4 doubles at a time
    # i is in rcx (element index, multiple of 4)
    # We'll use r8 as pointer offset or just compute addresses.
    # Let's use:
    #   rcx = index (0, 4, 8, ...)
    #   r8 = x + 8*rcx
    #   r9 = y + 8*rcx  (using r9 as callee... wait r9 is caller-saved, fine)
    
    # Actually, let's use r8 for x offset and r9 for y offset.
    # Or simpler: use rsi (x) and rdx (y) as base, and add 8*rcx each iteration.
    # But modifying rsi and rdx would break things if we needed them later. We don't, but let's be clean.
    # Let's save original rsi, rdx in r8, r9.
    mov     r8, rsi
    mov     r9, rdx

    # Vector loop
    xor     rcx, rcx
.Lvec_loop:
    cmp     rcx, rax
    jge     .Lvec_done

    # Compute addresses: r8 + 8*rcx, r9 + 8*rcx
    # 8*rcx = rcx << 3
    lea     r10, [r8 + rcx*8]
    lea     r11, [r9 + rcx*8]

    # Load x[i..i+3] into ymm1
    vmovupd   ymm1, [r10]
    # Multiply by a
    vmulpd    ymm1, ymm1, ymm0
    # Load y[i..i+3] into ymm2 (use ymm2, caller-saved)
    vmovupd   ymm2, [r11]
    # Add
    vaddpd    ymm1, ymm1, ymm2
    # Store back to y
    vmovupd   [r11], ymm1

    # Advance index by 4
    add     rcx, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar part: handle remaining n - (rcx/4)*4 elements
    # rcx is now the number of elements processed in vector part (multiple of 4)
    # We need to process from index rcx to n-1

    # If rcx == n, we're done
    cmp     rcx, rdi
    je      .Ldone

    # Scalar loop
.Lscalar_loop:
    # Current index is in rcx
    # Address: r8 + 8*rcx, r9 + 8*rcx
    lea     r10, [r8 + rcx*8]
    lea     r11, [r9 + rcx*8]

    # Load x[rcx]
    vmovsd    xmm1, [r10]
    # Multiply by a (a is in low 64 bits of ymm0)
    vmulsd    xmm1, xmm1, ymm0
    # Load y[rcx]
    vmovsd    xmm2, [r11]
    # Add
    vaddsd    xmm1, xmm1, xmm2
    # Store
    vmovsd    [r11], xmm1

    # Advance
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
