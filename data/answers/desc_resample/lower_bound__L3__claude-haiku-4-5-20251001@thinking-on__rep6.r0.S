.globl lower_bound
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	
	# Save callee-saved registers
	pushq %r12
	pushq %r13
	
	# r9 = query index counter
	xorq %r9, %r9
	
.loop_queries:
	# Check if we've processed all q queries
	cmpq %rdx, %r9
	jge .done
	
	# Load current query key: rax = keys[i]
	movq (%rcx,%r9,8), %rax
	
	# Initialize binary search boundaries
	xorq %r10, %r10		# r10 = left = 0
	movq %rdi, %r11		# r11 = right = n
	
.binary_search:
	# While left < right
	cmpq %r11, %r10
	jge .binary_search_done
	
	# Compute mid = (left + right) / 2
	movq %r10, %r12
	addq %r11, %r12
	shrq $1, %r12
	
	# Load sorted[mid] into r13
	movq (%rsi,%r12,8), %r13
	
	# Compare sorted[mid] with key (rax)
	cmpq %rax, %r13
	jl .search_right		# if sorted[mid] < key, search right
	
	# sorted[mid] >= key, so search left half (including mid)
	movq %r12, %r11		# right = mid
	jmp .binary_search
	
.search_right:
	# sorted[mid] < key, so search right half
	movq %r12, %r10		# left = mid
	incq %r10			# left = mid + 1
	jmp .binary_search
	
.binary_search_done:
	# Store result: idx[i] = left (which is in r10)
	movq %r10, (%r8,%r9,8)
	
	# Move to next query
	incq %r9
	jmp .loop_queries
	
.done:
	# Restore callee-saved registers (in reverse order)
	popq %r13
	popq %r12
	ret
