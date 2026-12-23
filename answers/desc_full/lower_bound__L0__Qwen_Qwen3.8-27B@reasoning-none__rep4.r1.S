	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments
	movq %rdi, %r12  # n
	movq %rsi, %r13  # sorted
	movq %rdx, %r14  # q
	movq %rcx, %r15  # keys
	movq %r8,  %rbx  # idx

	# t = 0
	movq $0, %r10

.Louter_loop:
	cmpq %r14, %r10
	jae .Ldone

	# keys[t]
	movq (%r15, %r10, 8), %r11  # r11 = keys[t]

	# lo = 0, hi = n
	movq $0, %r14     # lo = 0 (using %r14 for lo, but %r14 was q... let me use different regs)
	# Let me use:
	# %r14 = lo
	# %r15 = hi -- but %r15 is keys. Conflict.
	# I need to save keys elsewhere or use different approach.

	# Let me use:
	# %r14 = lo
	# %r8  = hi
	# %r9  = mid (temp)
	# %r11 = keys[t]
	# %r10 = t
	# %rbx = idx
	# %r12 = n
	# %r13 = sorted

	movq $0, %r14     # lo = 0
	movq %r12, %r8    # hi = n

	# If lo >= hi, skip search
	cmpq %r8, %r14
	jge .Lstore_idx

.Lbinary_search:
	# mid = lo + (hi - lo) / 2
	movq %r8, %r9     # r9 = hi
	subq %r14, %r9    # r9 = hi - lo
	shr $1, %r9       # r9 = (hi - lo) / 2
	addq %r14, %r9    # r9 = mid

	# sorted[mid]
	movq (%r13, %r9, 8), %rax  # rax = sorted[mid]

	# Compare sorted[mid] < keys[t]
	cmpq %r11, %rax
	jl .Lupdate_lo

	# hi = mid
	movq %r9, %r8
	cmpq %r8, %r14
	jl .Lbinary_search
	jmp .Lstore_idx

.Lupdate_lo:
	# lo = mid + 1
	addq $1, %r9
	movq %r9, %r14
	cmpq %r8, %r14
	jl .Lbinary_search
	jmp .Lstore_idx

.Lstore_idx:
	# idx[t] = lo
	movq %r14, (%rbx, %r10, 8)

	# t++
	addq $1, %r10
	jmp .Louter_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popl %rbp
	ret

	.size lower_bound, .-lower_bound
