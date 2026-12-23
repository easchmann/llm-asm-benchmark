	.text
	.globl sort8
	.type sort8, @function

sort8:
    # System V calling convention:
    #   rdi = n
    #   rsi = a (pointer to long array)
    
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq  %rdi, %r12      # n
    movq  %rsi, %r13      # a
    
    # Check if n == 0
    testq %r12, %r12
    jz    .Ldone_sort8
    
    # Outer loop: for (g = 0; g < n; g += 8)
    # We'll use r14 as the base pointer to the current 8-element block
    # r15 as the end pointer (a + n)
    
    movq  %r13, %r14      # current block pointer
    leaq  (%r13, %r12, 8), %r15  # end pointer = a + n*8 bytes
    
.Louter_loop:
    # Process one block of 8 longs starting at r14
    # Load all 8 elements into registers
    # Using 8 general-purpose registers for the 8 values
    # We'll use: rax, rcx, rdx, r8, r9, r10, r11, and one more
    # Actually, let's use a different approach with explicit register assignments
    
    # Let's label the 8 elements:
    # v[0] -> rax
    # v[1] -> rcx
    # v[2] -> rdx
    # v[3] -> r8
    # v[4] -> r9
    # v[5] -> r10
    # v[6] -> r11
    # v[7] -> r15? No, r15 is used. Let me reorganize.
    
    # Actually, I need to be careful. Let me use different registers.
    # r14 is the block base. r15 is the end. r12 is n. r13 is a.
    # Free registers: rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    
    # But rsi and rdi might be clobbered... Actually in this function, 
    # we don't need to preserve rsi and rdi as they're input args.
    # But the System V ABI says caller-saved registers can be clobbered.
    # However, we should preserve rbx, r12-r15 as callee-saved, which we've already saved/restored.
    
    # Let me reload the approach. I'll use:
    # v[0] in rax, v[1] in rcx, v[2] in rdx, v[3] in r8
    # v[4] in r9, v[5] in r10, v[6] in r11, v[7] in rbx
    # (rbx is already pushed, so we can use it after restoring, but we pushed it)
    # Wait, we pushed rbx. Let's just use it since we'll pop it at the end.
    
    # Actually, let me just save all 8 values to the stack or use available registers.
    # Since we have push rbx already, rbx is available for us to use and we'll pop it at end.
    
    # Load 8 longs from memory at r14
    movq  0*8(%r14), %rax   # v[0]
    movq  1*8(%r14), %rcx   # v[1]
    movq  2*8(%r14), %rdx   # v[2]
    movq  3*8(%r14), %r8    # v[3]
    movq  4*8(%r14), %r9    # v[4]
    movq  5*8(%r14), %r10   # v[5]
    movq  6*8(%r14), %r11   # v[6]
    movq  7*8(%r14), %rbx   # v[7]
    
    # Now perform the 19 compare-exchange operations
    # NET[0] = {0, 1}: compare v[0] and v[1]
    cmpq  %rcx, %rax
    jle   .Lce0_done
    xchgq %rax, %rcx
.Lce0_done:
    
    # NET[1] = {2, 3}: compare v[2] and v[3]
    cmpq  %r8, %rdx
    jle   .Lce1_done
    xchgq %rdx, %r8
.Lce1_done:
    
    # NET[2] = {4, 5}: compare v[4] and v[5]
    cmpq  %r10, %r9
    jle   .Lce2_done
    xchgq %r9, %r10
.Lce2_done:
    
    # NET[3] = {6, 7}: compare v[6] and v[7]
    cmpq  %rbx, %r11
    jle   .Lce3_done
    xchgq %r11, %rbx
.Lce3_done:
    
    # NET[4] = {0, 2}: compare v[0] and v[2]
    cmpq  %rdx, %rax
    jle   .Lce4_done
    xchgq %rax, %rdx
.Lce4_done:
    
    # NET[5] = {1, 3}: compare v[1] and v[3]
    cmpq  %r8, %rcx
    jle   .Lce5_done
    xchgq %rcx, %r8
.Lce5_done:
    
    # NET[6] = {4, 6}: compare v[4] and v[6]
    cmpq  %r11, %r9
    jle   .Lce6_done
    xchgq %r9, %r11
.Lce6_done:
    
    # NET[7] = {5, 7}: compare v[5] and v[7]
    cmpq  %rbx, %r10
    jle   .Lce7_done
    xchgq %r10, %rbx
.Lce7_done:
    
    # NET[8] = {1, 2}: compare v[1] and v[2]
    cmpq  %rdx, %rcx
    jle   .Lce8_done
    xchgq %rcx, %rdx
.Lce8_done:
    
    # NET[9] = {5, 6}: compare v[5] and v[6]
    cmpq  %r11, %r10
    jle   .Lce9_done
    xchgq %r10, %r11
.Lce9_done:
    
    # NET[10] = {0, 4}: compare v[0] and v[4]
    cmpq  %r9, %rax
    jle   .Lce10_done
    xchgq %rax, %r9
.Lce10_done:
    
    # NET[11] = {3, 7}: compare v[3] and v[7]
    cmpq  %rbx, %r8
    jle   .Lce11_done
    xchgq %r8, %rbx
.Lce11_done:
    
    # NET[12] = {1, 5}: compare v[1] and v[5]
    cmpq  %r10, %rcx
    jle   .Lce12_done
    xchgq %rcx, %r10
.Lce12_done:
    
    # NET[13] = {2, 6}: compare v[2] and v[6]
    cmpq  %r11, %rdx
    jle   .Lce13_done
    xchgq %rdx, %r11
.Lce13_done:
    
    # NET[14] = {1, 4}: compare v[1] and v[4]
    cmpq  %r9, %rcx
    jle   .Lce14_done
    xchgq %rcx, %r9
.Lce14_done:
    
    # NET[15] = {3, 6}: compare v[3] and v[6]
    cmpq  %r11, %r8
    jle   .Lce15_done
    xchgq %r8, %r11
.Lce15_done:
    
    # NET[16] = {2, 4}: compare v[2] and v[4]
    cmpq  %r9, %rdx
    jle   .Lce16_done
    xchgq %rdx, %r9
.Lce16_done:
    
    # NET[17] = {3, 5}: compare v[3] and v[5]
    cmpq  %r10, %r8
    jle   .Lce17_done
    xchgq %r8, %r10
.Lce17_done:
    
    # NET[18] = {3, 4}: compare v[3] and v[4]
    cmpq  %r9, %r8
    jle   .Lce18_done
    xchgq %r8, %r9
.Lce18_done:
    
    # Store back the sorted values
    movq  %rax, 0*8(%r14)
    movq  %rcx, 1*8(%r14)
    movq  %rdx, 2*8(%r14)
    movq  %r8,  3*8(%r14)
    movq  %r9,  4*8(%r14)
    movq  %r10, 5*8(%r14)
    movq  %r11, 6*8(%r14)
    movq  %rbx, 7*8(%r14)
    
    # Advance to next block
    addq  $64, %r14
    cmpq  %r15, %r14
    jl    .Louter_loop
    
.Ldone_sort8:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    
	.size sort8, .-sort8
