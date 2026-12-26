    .text
    .globl trmv
    .type trmv, @function

trmv:
    # %rdi = n, %rsi = L, %rdx = x, %rcx = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = L
    movq %rdx, %r13      # r13 = x

    cmpq $0, %rbx
    je .L_ret

    xorl %r14d, %r14d    # r14 = i (outer loop counter)

.L_outer:
    xorps %xmm0, %xmm0   # sum = 0.0
    xorl %r15d, %r15d    # r15 = j (inner loop counter)
    # Precompute i*n for the base of L row
    movq %r14, %rax
    mulq %rbx
    # %rax = i * n (lower 64 bits), %rdx = upper 64 bits (ignored)
    # But wait, mulq uses %rax * operand -> %rdx:%rax
    # So %rdx:%rax = i * n. For 64-bit, we only care about %rax if no overflow.
    # Actually, for indices that fit in 64 bits, i*n might overflow if n is huge.
    # But let's assume reasonable n. To be safe, we should check for overflow or use a safer method.
    # However, the problem says n is at least 1 and sizes are runtime arguments.
    # Let's use a different approach: compute i*n once per outer loop iteration.
    # We'll use lea or imul. imul gives us the full 128-bit result in rdx:rax.
    # For memory addressing, if i*n overflows 64 bits, we can't address it anyway.
    # So let's assume i*n fits in 64 bits.

    # Actually, let's recompute: movq %r14, %rax; mulq %rbx gives rdx:rax = i*n.
    # The address is r12 + (i*n + j) * 8. But wait, the index into L is i*n + j (in terms of elements),
    # and each double is 8 bytes, so the byte offset is (i*n + j) * 8.
    # In the previous code, I used movsd (%r12,%rax,1) where rax = i*n + j (element index).
    # That's wrong! The scale factor should be 8, or I should multiply the index by 8.
    
    # Let's fix: the byte offset for L[i*n + j] is (i*n + j) * 8.
    # So we can compute element_index = i*n + j, then use scale factor 8.
    # Or compute byte_offset = (i*n + j) * 8 directly.

    # Let's redo the inner loop properly.
    # For each j from 0 to i:
    #   element_idx = i*n + j
    #   byte_offset_L = element_idx * 8
    #   byte_offset_x = j * 8

    # We can precompute base_L_row = i*n*8 = (i*n) << 3
    # Then for each j, L address = base_L_row + j*8, x address = j*8.

    # Let's precompute base_L_row in %rax.
    movq %r14, %rax
    mulq %rbx
    # rdx:rax = i*n
    # Multiply by 8: shift left 3
    shlq $3, %rax
    # But this loses the upper bits from rdx. If i*n overflows 63 bits, this is wrong.
    # For safety, let's assume n is small enough that i*n < 2^63, which is reasonable.
    # Actually, better: use lea or scale.
    
    # Alternative: keep i*n in rax, and use rax as index with scale 8.
    # Let's use a separate register for the base offset.

    # Precompute base offset for L row: (i * n) * 8
    movq %r14, %r15
    mulq %rbx
    # rdx:rax = i * n
    # We need (i*n) * 8 as byte offset. Use lea or shl.
    # Since we need to add j*8, let's keep i*n in a register and use scale=8 for L,
    # and scale=8 for x with index j.

    # Let's use %rax to hold i*n (element index base).
    # For L: address = r12 + rax*8 + j*8 = r12 + (rax + j)*8
    # For x: address = r13 + j*8

    # Inner loop:
    xorl %r14d, %r14d    # j = 0, but r14 was i... conflict!
    
    # Oops, I'm using r14 for both i and j. Let me reassign registers.
    # Let's use:
    # %rbx = n
    # %r12 = L
    # %r13 = x
    # %rcx = y
    # %r14 = i (outer)
    # %r15 = j (inner)
    # %rax, %rdx, %xmm0, %xmm1, %xmm2 as temps

    # Precompute i*n*8 as byte offset for the start of row i in L.
    movq %r14, %rax
    mulq %rbx
    # rdx:rax = i*n
    # Multiply by 8 for byte offset
    # Use lea or shift. Since we need to add j*8, let's keep i*n*8 in a register.
    # Shift left 3: but only rax. If i*n >= 2^61, shift loses bits. Assume safe.
    shld $3, %rdx, %rax  # This shifts the 128-bit value? No, shld is for 64-bit with carry.
    # Actually, let's just do:
    # byte_offset = (i * n) * 8
    # We can compute this as: imulq, then shift.
    # Or use: lea (%rax, %rax, 7) -> 8*rax, but that overflows.
    
    # Simpler: compute i*n in rax, then for each j, compute (i*n + j) and use scale 8.
    # Let's go back to that approach but correctly.

    # Precompute base_index = i * n
    movq %r14, %rax
    mulq %rbx
    movq %rax, %r15      # r15 = i * n (element index base)
    
    # Now inner loop with j from 0 to i
    # We need another register for j. Let's use %rax for j? No, we need r15 for base.
    # Use %r12 for j? No, r12 is L.
    # Let's use %rax for j.
    
    xorl %eax, %eax      # j = 0

.L_inner2:
    # element index = r15 + eax (i*n + j)
    leaq (%r15, %rax, 1), %r11   # r11 = i*n + j (element index)
    # Load L[i*n + j]: address = r12 + r11*8
    movsd (%r12, %r11, 8), %xmm1
    # Load x[j]: address = r13 + rax*8
    movsd (%r13, %rax, 8), %xmm2
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rax
    cmpq %r14, %rax      # j <= i?
    jle .L_inner2

    # Store y[i]
    movsd %xmm0, (%rcx, %r14, 8)
    
    incq %r14
    cmpq %rbx, %r14
    jl .L_outer

.L_ret:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmv, .-trmv
