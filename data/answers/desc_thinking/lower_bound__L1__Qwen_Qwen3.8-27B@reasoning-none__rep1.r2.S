	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
	# System V ABI:
	#   rdi = n
	#   rsi = sorted
	#   rdx = q
	#   rcx = keys
	#   r8  = idx
	# return: void (nothing)

	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Save arguments in callee-saved registers
	mov %rdi, %r12   # r12 = n
	mov %rsi, %r13   # r13 = sorted
	mov %rdx, %r14   # r14 = q
	mov %rcx, %r15   # r15 = keys
	mov %r8, %rbx    # rbx = idx

	# Loop over each query
	xor %rax, %rax   # rax = t (query index)

L_outer:
	# t = rax
	# If rax >= r14 (q), break
	cmp %rax, %r14
	jge L_done

	# Get key = keys[t] = keys + t * 8
	lea (%r15, %rax, 8), %rcx   # rcx = &keys[t]
	mov (%rcx), %rdi            # rdi = keys[t]

	# Binary search for lower_bound of rdi in sorted[0..n)
	# r12 = n
	# r13 = sorted
	# lo = 0, hi = n

	xor %rsi, %rsi              # rsi = lo = 0
	mov %r12, %r8               # r8 = hi = n

L_binsearch:
	# while rsi < r8:
	cmp %rsi, %r8
	jge L_bs_done               # if lo >= hi, done

	# Compute mid = (lo + hi) / 2
	# Save hi temporarily, compute mid
	mov %r8, %rcx
	add %rsi, %rcx
	shr $1, %rcx
	# rcx = mid

	# sorted[mid] = sorted + mid * 8
	lea (%r13, %rcx, 8), %rdx
	mov (%rdx), %rdx            # rdx = sorted[mid]

	# Compare sorted[mid] >= keys[t] (rdi)
	# For signed comparison
	cmp %rdi, %rdx
	jge L_go_left                # if sorted[mid] >= keys[t], hi = mid

	# else lo = mid + 1
	add $1, %rcx
	mov %rcx, %rsi
	jmp L_binsearch

L_go_left:
	# hi = mid
	mov %rcx, %r8
	jmp L_binsearch

L_bs_done:
	# rsi = lo = answer
	# idx[t] = rsi
	lea (%rbx, %rax, 8), %rcx
	mov %rsi, (%rcx)

	# Next query
	add $1, %rax
	jmp L_outer

L_done:
	# Cleanup
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
