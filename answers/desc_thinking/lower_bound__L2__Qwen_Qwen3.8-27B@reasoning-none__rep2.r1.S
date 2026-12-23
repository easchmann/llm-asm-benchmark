	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
	# rdi = n
	# rsi = sorted
	# rdx = q
	# rcx = keys
	# r8  = idx

	# Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12  # n
	mov %rsi, %r13  # sorted
	mov %rdx, %r14  # q
	mov %rcx, %r15  # keys
	mov %r8, %rbx   # idx

	# Loop over q keys
	test %r14, %r14
	je .Ldone

.Lloop_keys:
	# Process key at r15
	mov (%r15), %rax   # key value

	# Binary search for lower_bound of %rax in sorted[0..n)
	# lo = 0, hi = n
	mov $0, %rcx       # lo
	mov %r12, %rdx     # hi

.Lbinary_search:
	# while lo < hi
	cmp %rdx, %rcx
	jge .Lfound

	# mid = lo + (hi - lo) / 2
	mov %rcx, %r10
	sub %rcx, %rdx
	shr $1, %rdx
	add %rcx, %rdx
	# %rdx = mid

	# Compare sorted[mid] with key
	mov (%r13, %rdx, 8), %r9
	cmp %rax, %r9
	# if sorted[mid] < key, lo = mid + 1
	# else hi = mid
	jl .Lgo_right
	# sorted[mid] >= key, hi = mid
	mov %rdx, %rdx
	jmp .Lbinary_search

.Lgo_right:
	add $1, %rdx
	mov %rdx, %rcx
	jmp .Lbinary_search

.Lfound:
	# %rcx is the answer (lo)
	mov %rcx, (%rbx)

	# Advance to next key
	add $8, %r15
	add $8, %rbx
	dec %r14
	jne .Lloop_keys

.Ldone:
	# epilogue
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size lower_bound, .-lower_bound

	.section .note.GNU-stack, "", @progbits
