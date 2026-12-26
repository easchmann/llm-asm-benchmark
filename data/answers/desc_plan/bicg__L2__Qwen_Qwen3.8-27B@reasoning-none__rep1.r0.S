.section .text
.globl bicg
.align 16

bicg:
    # System V AMD64 ABI
    # %edi = m
    # %esi = n
    # %edx = A (n x m, row-major)
    # %rcx = s (length m, output)
    # %r8  = q (length n, output)
    # %r9  = p (length m, input)
    # 7th arg on stack: r (length n, input)

    # Push callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq %rsp, %rbp

    # Load r pointer from stack
    # At entry:
    # rsp+0: ret
    # rsp+8: r (7th arg)
    # After pushes:
    # rsp+0: rbp
    # rsp+8: r15
    # rsp+16: r14
    # rsp+24: r13
    # rsp+32: r12
    # rsp+40: rbx
    # rsp+48: ret
    # rsp+56: r
    # Wait, let's trace:
    # Entry: RSP points to ret addr? No, RSP points to return address on call.
    # Push rbx -> RSP-8
    # Push r12 -> RSP-16
    # Push r13 -> RSP-24
    # Push r14 -> RSP-32
    # Push r15 -> RSP-40
    # Push rbp  -> RSP-48
    # So [RSP+56] contains the original [RSP_entry+8] which is `r`.
    # Let's verify:
    # Entry RSP = X
    # [X+0] = ret
    # [X+8] = r
    # After 5 pushes, RSP = X - 40
    # [RSP+0] = rbp (saved)
    # [RSP+8] = r15 (saved)
    # [RSP+16] = r14 (saved)
    # [RSP+24] = r13 (saved)
    # [RSP+32] = r12 (saved)
    # [RSP+40] = rbx (saved)
    # [RSP+48] = ret
    # [RSP+56] = r
    movq 56(%rsp), %r12  # r -> r12

    # Save arguments to callee-saved regs
    movq %edi, %r14      # m -> r14
    movq %esi, %r15      # n -> r15
    movq %rcx, %rbx      # s -> rbx

    # Pointers:
    # %r12 = r
    # %rbx = s
    # %r13 = A (will hold current row pointer)
    # %r8  = q
    # %r9  = p
    # %r14 = m
    # %r15 = n
    movq %rdx, %r13      # A -> r13 (current row base)

    # Zero s (length m)
    # s is in %rbx
    # m is in %r14
    testq %r14, %r14
    je 1f
    # Loop to zero s
    # Use AVX for 4 doubles at a time
    # Zero vector in ymm0
    vmovapd %ymm0, %xmm0  # Clear upper bits? No, just set zero.
    # Actually, we can just use vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm0, %ymm0, %ymm0
    
    movq %rbx, %r10       # temp ptr for s
    movq %r14, %r11       # count
    # Align? Problem doesn't guarantee 32-byte alignment. Use vmovupd.
.Lzero_s_loop:
    cmpq $4, %r11
    jl .Lzero_s_tail
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r11
    jmp .Lzero_s_loop
.Lzero_s_tail:
    testq %r11, %r11
    je 1f
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    subq $1, %r11
    jmp .Lzero_s_tail
1:

    # Main loop over rows i = 0 to n-1
    # %r15 = n (count)
    # %r13 = A (current row start)
    # %r8  = q (current output)
    # %r12 = r (current input)
    # %r9  = p (base, invariant)
    # %rbx = s (base, invariant)
    # %r14 = m (invariant)

    testq %r15, %r15
    je .Ldone

.Louter_loop:
    # Load r_i
    # %r12 points to current r[i]
    vmovsd (%r12), %xmm0
    # Broadcast r_i to ymm1
    vbroadcastsd (%r12), %ymm1

    # Initialize acc_q to 0
    vpxor %ymm2, %ymm2, %ymm2  # acc_q in ymm2

    # Inner loop over columns j
    # %r13 points to current A[i][0]
    # %r9 points to p[0]
    # %rbx points to s[0]
    # %r14 = m
    movq %r13, %r10  # A_curr
    movq %r9, %r11   # p_curr
    movq %rbx, %r10  # Wait, r10 is used. Let's use different regs.
    
    # Let's re-assign:
    # %r10 = A_curr
    # %r11 = p_curr
    # %r12 is r_base, but we already loaded r_i. We need r_base to increment later.
    # Let's keep r_base in a reg.
    # We have %r12 = r pointer. We can't overwrite it if we need it for next row.
    # We loaded r_i. We need to increment r pointer for next row.
    # So %r12 holds r pointer.
    # Let's use:
    # %r10 = A_curr
    # %r11 = p_curr
    # %r15 = m? No, r15 is n.
    # We need a counter for m.
    # Let's use %r13? No, r13 is A_base.
    # Let's use %rax? It's volatile.
    # Let's use %r10 for A_curr, %r11 for p_curr, %rax for s_curr.
    # And we need a loop counter for m. We can reuse %r14? No, m is needed for stride.
    # We can decrement a copy of m.
    
    movq %r13, %r10  # A_curr
    movq %r9, %r11   # p_curr
    movq %rbx, %rax  # s_curr
    movq %r14, %rcx  # counter for j (m)
    
    # Note: %rcx is clobbered here. Is it OK? Yes, caller saved.
    # But we saved args. %rcx was s, now in %rbx. So %rcx is free.

    testq %rcx, %rcx
    je .Linner_end

.Linner_loop:
    cmpq $4, %rcx
    jl .Linner_tail
    # Vector body
    # Load A_vec
    vmovupd (%r10), %ymm0
    # Load p_vec
    vmovupd (%r11), %ymm3
    # Load s_vec
    vmovupd (%rax), %ymm4
    
    # acc_q += A * p
    vmulpd %ymm3, %ymm0, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    # s_new = s + A * r_i
    # ymm1 is r_i broadcast
    vmulpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    
    # Update pointers
    addq $32, %r10
    addq $32, %r11
    addq $32, %rax
    subq $4, %rcx
    jmp .Linner_loop

.Linner_tail:
    testq %rcx, %rcx
    je .Linner_end
    # Scalar tail
    # Load A
    vmovsd (%r10), %xmm0
    # Load p
    vmovsd (%r11), %xmm1
    # Load s
    vmovsd (%rax), %xmm2  # Wait, ymm2 is acc_q. We need to add to it.
    # Let's handle tail accumulation carefully.
    # acc_q is in ymm2 (vector).
    # We can add scalar to first element of ymm2?
    # Or use a separate scalar acc?
    # Since tail is small, let's just add to ymm2[0] or similar.
    # Actually, simpler: just accumulate in a scalar register and add to ymm2[0] at end?
    # Or just do:
    # xmm3 = A * p
    # acc_q_scalar += xmm3
    # But we want to avoid branching.
    # Let's just add to ymm2.
    # vmulsd %xmm1, %xmm0, %xmm3
    # vaddsd %xmm3, %xmm2? No, ymm2 is vector.
    # Let's just use the first 64 bits of ymm2 for tail additions?
    # That's messy.
    # Alternative: Keep acc_q as scalar xmm?
    # If we do scalar for tail, we lose AVX efficiency for tail (which is tiny).
    # Let's assume we add to ymm2 element 0.
    vmulsd %xmm1, %xmm0, %xmm3
    # Add xmm3 to ymm2[0]
    # Extract ymm2[0], add, insert back?
    # Or just:
    # vaddsd %xmm3, %xmm2 (low 64 bits of ymm2)
    # This modifies ymm2[0]. The other 3 elements remain from vector part.
    # This is correct because horizontal sum will sum all 4.
    vaddsd %xmm3, %xmm2  # Updates low 64 bits of ymm2
    
    # Update s
    # s_new = s + A * r_i
    # ymm1 is r_i broadcast.
    # vmulsd %xmm1, %xmm0, %xmm4
    # vaddsd %xmm4, %xmm5 (where xmm5 is s)
    vmulsd %xmm1, %xmm0, %xmm4
    # Need to load s again or keep it? We loaded s into xmm2? No, I used xmm2 for s above?
    # Wait, in Linner_tail:
    # I wrote: vmovsd (%rax), %xmm2. But ymm2 is acc_q!
    # Conflict.
    # Let's re-do tail loads.
    # We need:
    # A: %xmm5
    # p: %xmm6
    # s: %xmm7
    # acc_q is in %ymm2
    # r_i is in %ymm1 (broadcast)
    
    # Let's restart tail logic cleanly.
    
    # (Corrected Tail)
    # We are in .Linner_tail with rcx > 0.
    # Pointers: r10 (A), r11 (p), rax (s)
    # Acc: ymm2
    # r_i: ymm1
    
    # Loop
.Linner_tail_loop:
    vmovsd (%r10), %xmm5  # A
    vmovsd (%r11), %xmm6  # p
    vmovsd (%rax), %xmm7  # s
    
    # q part: acc += A*p
    vmulsd %xmm6, %xmm5, %xmm8
    vaddsd %xmm8, %xmm2  # Add to low part of ymm2
    
    # s part: s = s + A*r
    vmulsd %xmm1, %xmm5, %xmm8 # r_i * A
    vaddsd %xmm8, %xmm7
    vmovsd %xmm7, (%rax)
    
    addq $8, %r10
    addq $8, %r11
    addq $8, %rax
    subq $1, %rcx
    testq %rcx, %rcx
    jnz .Linner_tail_loop

.Linner_end:
    # Horizontal sum of ymm2 to get q[i]
    # ymm2 contains 4 partial sums.
    # Move to xmm0
    vmovdqa %xmm2, %xmm0
    # Shuffle upper 128 to xmm1
    vshufpd $0b1001, %xmm2, %xmm1  # Swap 128-bit halves?
    # vshufpd $1100b:
    # dst[0] = src[2], dst[1] = src[3], dst[2] = src[0], dst[3] = src[1]
    # So xmm1 will have upper half of ymm2.
    vaddpd %xmm1, %xmm0
    # Now xmm0 has [a+b, c+d, ...]
    # Shuffle upper 64 of xmm0 to add to lower 64
    vshufpd $0b0101, %xmm0, %xmm1  # Swap 64-bit lanes?
    # vshufpd $0101b:
    # dst[0] = src[1], dst[1] = src[0]... wait.
    # We want dst[0] = src[1].
    # vshufpd $1010b?
    # Let's just use vshufpd $1010b to swap pairs?
    # Actually, simpler:
    # vshufpd $0100b: dst[0]=src[1], dst[1]=src[1], dst[2]=src[1], dst[3]=src[1]
    vshufpd $0100b, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0
    # Now xmm0[0] is the sum.
    
    # Store q[i]
    vmovsd %xmm0, (%r8)
    
    # Update pointers for next row
    addq $8, %r8       # q += 1
    addq $8, %r12      # r += 1
    # A += m * 8
    # m is in r14
    movq %r14, %rcx
    imulq $8, %rcx
    addq %rcx, %r13
    
    decq %r15
    testq %r15, %r15
    jnz .Louter_loop

.Ldone:
    # Epilogue
    # Restore registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
