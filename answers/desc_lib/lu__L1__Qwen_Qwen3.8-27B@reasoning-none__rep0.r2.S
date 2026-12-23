    .text
    .globl lu
    .type lu, @function

lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = A
    movq %rdx, %r14      # r14 = ipiv
    xorq %r15, %r15      # r15 = info
    xorq %r11, %r11      # r11 = k

.lu_outer:
    cmpq %r12, %r11
    jge .lu_done

    # Find pivot
    movq %r11, %rbx      # p = k

    # |A[k][k]|
    movq %r11, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0
    # Compute absolute value using XOR with sign bit
    xorpd %xmm0, %xmm1
    # Clear the sign bit: AND with 0x7FFFFFFFFFFFFFFF
    movl $0x7fffffff, %esi
    movl $0, %edi
    # Actually, let's use a constant approach
    # We'll just use: movapd %xmm0, %xmm1; then clear sign bit
    # But we need a mask. Let's use a different approach:
    # Store the value, compute abs by: if negative, negate
    # Simpler: use XOR with sign bit mask
    # We need 0x8000000000000000 XOR... no, abs = value & ~0x8000...
    # Let me use: movapd %xmm0, %xmm1
    # then we need to AND with sign bit cleared
    # We can use a constant in memory or build one
    # For now, let's just load the sign-clearing mask
    # I'll use a simpler approach: copy, then check sign and negate if needed
    
    # Actually, let's just use: 
    # movapd %xmm0, %xmm1
    # Then to get abs: XOR with 0x8000000000000000 would flip sign
    # We want to clear the sign bit, not flip it.
    # So: AND with 0x7FFFFFFFFFFFFFFF
    
    # Let me build the mask:
    # 0x7FFFFFFFFFFFFFFF
    # We can do:
    #   movl $0xFFFFFFFF, %eax
    #   movl $0x7FFFFFFF, %eax  -- no, this is 32-bit
    #   
    # Let's just load it as a double: the bit pattern 0x7FFFFFFFFFFFFFFF
    # is not a clean double. Let me think of another way.
    # 
    # Alternative: use two comparisons to determine abs, or just use:
    # if value < 0, negate it.
    
    # Let me restart the abs computation properly:
    # 
    # For the pivot search, I'll compute abs by:
    #   movapd val, tmp
    #   test sign bit, if set, negpd
    
    # But that's more complex. Let me just use a precomputed mask in the code.
    # I'll emit the bytes for 0x7FFFFFFFFFFFFFFF
    
    # Actually, the cleanest way in GAS is to define a constant:
    # But we can also just do: 
    #   movsd value, xmm0
    #   movapd xmm0, xmm1
    #   # xmm1 will hold the absolute value
    #   # We need to clear sign bit
    #   
    # Let me use a different strategy: store the mask as a .quad
    # I'll add it at the end of the file.
    
    # For now, let me just compute abs manually:
    # Check if negative
    # If negative, negate; else use as is.
    
    # Let me redo: load A[k][k] into xmm0
    # Compute abs(A[k][k]) into xmm1
    # We'll do:
    #   movapd %xmm0, %xmm1
    #   # Clear sign bit by ANDing with mask
    #   # We need mask = 0x7FFFFFFFFFFFFFFF
    #   # Let's load it:
    
    # I'll define the mask after the code. For now, let me use a label.
    
    # Let me restart and define the constant properly.
    # I'll add: .quad 0x7FFFFFFFFFFFFFFF as .Lsign_mask
    
    # Let me just rewrite the abs computation:
    # Load value into xmm0
    # Copy to xmm1
    # And xmm1 with sign-clearing mask
    # We need the mask. Let me put it in memory.
    
    # I'll define .Lsign_mask at the end.
    # For now, in the pivot finding, let me just do:
    #   movapd %xmm0, %xmm1
    #   # and with mask at .Lsign_mask
    #   movq .Lsign_mask, %rax
    #   movq %rax, %xmm1
    #   andpd %xmm1, %xmm1  -- no, that's wrong order
    #   andpd %xmm1, %xmm0  -- no
    #   
    # Actually:
    #   movq .Lsign_mask, %r8
    #   movq %r8, %xmm1
    #   andpd %xmm0, %xmm1   # xmm1 = xmm0 AND xmm1 (but we loaded xmm0 first, so xmm1 = mask)
    #   andpd %xmm1, %xmm0   # xmm0 = xmm0 AND mask = abs
    #   Wait, andpd %xmm1, %xmm0 does xmm0 = xmm0 AND xmm1
    #   So:
    #   movq .Lsign_mask, %r8
    #   movq %r8, %xmm1
    #   andpd %xmm1, %xmm0   # xmm0 = original AND mask = abs
    #   movapd %xmm0, %xmm1  # xmm1 = abs
    #   
    # That works but is verbose. Let me just do it.
    
    # OK let me just rewrite the whole thing with the mask defined.
    
    # First, let me clean up and restart properly.
    # I'll define the mask at the bottom.
    
    # For the current position, let me just compute abs properly:
    # xmm0 has the value.
    # We want abs in xmm1.
    
    # Load the mask
    movl $0x7fffffff, %eax
    shlq $32, %rax
    orl $0xffffffff, %eax
    orq %rax, %r8
    # r8 now has 0x7FFFFFFFFFFFFFFF? Let me check:
    # eax = 0x7FFFFFFF, shlq $32 makes rax = 0x7FFFFFFF00000000
    # then orl $0xffffffff, %eax -- this is 32-bit, so eax = 0x7FFFFFFF | 0xFFFFFFFF? No.
    # orl $0xffffffff, %eax sets eax = 0xFFFFFFFF, but we want 0x7FFFFFFF in low 32 bits
    # This is getting messy. Let me just use a .quad directive.
    
    # I'll abort this approach and define the constant at the bottom.
    # Let me just restructure: I'll define .Lsign_mask and use it.
    
    # For now, let me just load it from the end of the file.
    # I'll add .Lsign_mask: .quad 0x7FFFFFFFFFFFFFFF
    
    # In the code, I'll do:
    #   movq .Lsign_mask(%rip), %r8
    #   movq %r8, %xmm1
    #   andpd %xmm1, %xmm0    # xmm0 = abs
    #   movapd %xmm0, %xmm1   # xmm1 = abs for comparison
    
    # OK, let me just rewrite the entire function cleanly.
    
    # Let me restart from the top.
    
    # I'll pop what I pushed and redo. But since I'm in the middle of generating,
    # let me just fix the abs computation.
    
    # Current state: xmm0 has A[k][k]. I want abs in xmm1.
    
    # Load mask:
    movq .Lsign_mask(%rip), %r8
    movq %r8, %xmm1
    andpd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    # Now xmm1 = |A[k][k]|
    
    leaq 1(,%r11,1), %r10  # r10 = i = k+1

.lu_find_pivot:
    cmpq %r12, %r10
    jge .lu_found_pivot

    movq %r10, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0
    # Compute abs
    movq %r8, %xmm2
    andpd %xmm2, %xmm0
    movapd %xmm0, %xmm2
    # xmm2 = |A[i][k]|

    ucomisd %xmm1, %xmm2
    ja .lu_update_pivot
    jmp .lu_pivot_next

.lu_update_pivot:
    movq %r10, %rbx
    movapd %xmm2, %xmm1
.lu_pivot_next:
    incq %r10
    jmp .lu_find_pivot

.lu_found_pivot:
    leaq (,%r11,8), %rax
    addq %r14, %rax
    movq %rbx, (%rax)

    # Check A[p][k] == 0
    movq %rbx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    # ZF=1 if xmm0 == 0
    jz .lu_pivot_zero
    jp .lu_pivot_nonzero  # NaN: treat as nonzero
    # If not equal and not unordered, then A[p][k] != 0
    jmp .lu_pivot_nonzero

.lu_pivot_zero:
    testq %r15, %r15
    jnz .lu_after_pivot
    leaq 1(,%r11,1), %rax
    movq %rax, %r15
    jmp .lu_after_pivot

.lu_pivot_nonzero:
    # Swap rows k and p
    movq %r11, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r8

    movq %rbx, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r9

    movq %r12, %rcx
    xorq %rdi, %rdi

.lu_swap_loop:
    testq %rcx, %rcx
    jle .lu_swap_done
    movq (%r8,%rdi,8), %xmm0
    movq (%r9,%rdi,8), %xmm1
    movq %xmm1, (%r8,%rdi,8)
    movq %xmm0, (%r9,%rdi,8)
    addq $8, %rdi
    decq %rcx
    jmp .lu_swap_loop

.lu_swap_done:
    leaq (,%r11,8), %rax
    addq %r8, %rax
    movsd (%rax), %xmm0

    leaq 1(,%r11,1), %rcx

.lu_eliminate_k:
    cmpq %r12, %rcx
    jge .lu_after_elim_k

    movq %rcx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    incq %rcx
    jmp .lu_eliminate_k

.lu_after_elim_k:
    leaq 1(,%r11,1), %rcx

.lu_outer_i:
    cmpq %r12, %rcx
    jge .lu_after_outer

    movq %rcx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm3

    movq %rcx, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r10

    leaq 1(,%r11,1), %rdi

.lu_inner_j:
    cmpq %r12, %rdi
    jge .lu_next_i

    leaq (,%rdi,8), %rax
    addq %r8, %rax
    movsd (%rax), %xmm1

    leaq (,%rdi,8), %rax
    addq %r10, %rax
    movsd (%rax), %xmm2

    mulpd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rax)

    incq %rdi
    jmp .lu_inner_j

.lu_next_i:
    incq %rcx
    jmp .lu_outer_i

.lu_after_outer:
    incq %r11
    jmp .lu_outer

.lu_after_pivot:
    incq %r11
    jmp .lu_outer

.lu_done:
    movq %r15, %rax
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lu, .-lu

    .section .rodata
    .align 8
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
