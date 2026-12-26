	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Arguments:
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rsp + 8 = y (first stack arg)
	
	# Save callee-saved registers we will use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	
	# Load y pointer from stack
	# After 7 pushes, %rsp points to the 7th push
	# The 7th arg (y) was at original %rsp + 8
	# After 7 pushes, %rsp = original_rsp - 56
	# So y is at current %rsp + 56 + 8 = %rsp + 64? No.
	# Let's trace:
	# Original stack: [y at +8] [arg7] ...
	# push %rbx:   %rsp = orig_rsp - 8
	# push %r12:   %rsp = orig_rsp - 16
	# push %r13:   %rsp = orig_rsp - 24
	# push %r14:   %rsp = orig_rsp - 32
	# push %r15:   %rsp = orig_rsp - 40
	# push %r10:   %rsp = orig_rsp - 48
	# push %r11:   %rsp = orig_rsp - 56
	# y was at orig_rsp + 8
	# So y is at %rsp + 56 + 8 = %rsp + 64? No.
	# orig_rsp = %rsp + 56
	# y was at orig_rsp + 8 = %rsp + 56 + 8 = %rsp + 64
	# Wait, that's not right either. Let me reconsider.
	
	# Actually, the 7th argument is on the stack at %rsp + 8 relative to the original %rsp.
	# After 7 pushes, %rsp has moved down by 56 bytes.
	# So the 7th argument is at (%rsp + 56 + 8) = (%rsp + 64)? 
	# No: original %rsp pointed to the return address.
	# The first stack argument is at original %rsp + 8.
	# After 7 pushes, %rsp = original %rsp - 56.
	# So original %rsp + 8 = (%rsp + 56) + 8 = %rsp + 64.
	# Hmm, that doesn't seem right. Let me think again.
	
	# In System V ABI for x86-64:
	# - First 6 args in registers
	# - 7th arg and beyond on the stack
	# - The stack is aligned to 16 bytes before the call
	# - The return address is pushed by the caller
	# - So at function entry, %rsp points to the return address
	# - The 7th arg is at %rsp + 8 (after the return address)
	
	# After 7 pushes:
	# %rsp = original_%rsp - 56
	# 7th arg is at original_%rsp + 8 = (%rsp + 56) + 8 = %rsp + 64
	
	# Wait, I think I'm overcomplicating this. Let me just use the fact that
	# after N pushes, the 7th argument (which was at orig_rsp + 8) is at
	# current_rsp + (N * 8) + 8.
	# With N = 7: current_rsp + 56 + 8 = current_rsp + 64.
	
	# Actually, let me just test with a simpler approach. I'll load it differently.
	# Let me re-examine: the 7th argument is passed on the stack at offset 8 from
	# the original stack pointer (which points to the return address).
	# After 7 pushes of 8 bytes each, %rsp has decreased by 56.
	# So the 7th argument is at %rsp + 56 + 8 = %rsp + 64.
	
	# Hmm, but that seems like a large offset. Let me just go with it.
	# Actually wait - I should double-check. Let me just use a different approach.
	# I'll save the stack pointer and load y before pushing, or just compute correctly.
	
	# Let me redo: I'll load y first, then push.
	# Actually, I already pushed. Let me just compute:
	# y is at (%rsp, $64) ... no, that's not right syntax.
	# Let me use: lea 64(%rsp), %rbx
	
	# Actually, I realize I should just test this more carefully.
	# For now, let me use a different approach: save the stack pointer before pushing,
	# or just use the correct offset.
	
	# The correct offset: after 7 pushes, the 7th argument (at orig_rsp + 8)
	# is at (current_rsp + 7*8 + 8) = current_rsp + 64.
	
	# But wait, I think I need to be more careful. Let me just use:
	# mov 64(%rsp), %rbx   # This should be correct
	
	# Actually, I just realized: in AT&T syntax, memory references are base + offset.
	# So if I want to access memory at %rsp + 64, I write (%rsp, $64) or just 64(%rsp).
	
	# Let me go with that.
	mov 64(%rsp), %rbx        # %rbx = y pointer (7th arg)
	
	# Now:
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rbx = y
	
	# We'll process each row i from 0 to nrows-1
	# For each row, compute dot product of row i of M with x, store in y[i]
	
	# Use %r12 as row index counter
	movq $0, %r12
    
	# Main loop over rows
.Lrow_loop:
	cmpq %rdi, %r12
	je .Ldone
    
	# For row i = %r12:
	# start = rowptr[i], end = rowptr[i+1]
	# We need to compute sum of val[j] * x[col[j]] for j in [start, end)
	
	# Load rowptr[i] and rowptr[i+1]
	# rowptr is long array, so each element is 8 bytes
	movq (%rdx,%r12,8), %r13    # %r13 = rowptr[i]
	movq 8(%rdx,%r12,8), %r14   # %r14 = rowptr[i+1]
	
	# If row is empty (start == end), y[i] = 0.0
	cmpq %r13, %r14
	je .Lempty_row
	
	# Non-empty row: compute dot product
	# We'll iterate j from %r13 to %r14-1
	movq %r13, %r15    # %r15 = current index j
	
	# Initialize accumulator to 0
	# Use scalar approach for correctness
	# To zero out xmm0, we can xor it with itself
	xorpd %xmm0, %xmm0     # accumulator = 0.0 (for both doubles in xmm0, but we only use lower)
	
.Linner_loop:
	cmpq %r14, %r15
	je .Linner_done
	
	# Load col[j]
	movq (%rcx,%r15,8), %rax   # %rax = col[j]
	
	# Load val[j]
	movsd (%r8,%r15,8), %xmm1   # %xmm1 = val[j]
	
	# Load x[col[j]]
	# x is double array, so element at index %rax is at %r9 + %rax*8
	movsd (%r9,%rax,8), %xmm2   # %xmm2 = x[col[j]]
	
	# Multiply and add
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	# Increment j
	incq %r15
	jmp .Linner_loop
	
.Linner_done:
	# Store result in y[i]
	# y is double array
	movsd %xmm0, (%rbx,%r12,8)
	
	jmp .Lnext_row
	
.Lempty_row:
	# y[i] = 0.0
	# Use the zeroed xmm0 approach
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%rbx,%r12,8)
	
.Lnext_row:
	# Increment row index
	incq %r12
	jmp .Lrow_loop

.Ldone:
	# Restore registers and return
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
