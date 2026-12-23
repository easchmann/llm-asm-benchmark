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
	# 
	# For each t in [0, q):
	#   idx[t] = lower_bound(sorted, n, keys[t])
	#   where lower_bound returns the smallest index i in [0,n] such that sorted[i] >= keys[t]
	
	# Save callee-saved registers we will use
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp
	
	mov %rdi, %r12  # n
	mov %rsi, %r13  # sorted
	mov %rdx, %r14  # q
	mov %rcx, %r15  # keys
	mov %r8, %rbx   # idx
	
	# Loop over q keys
	jmp .Lcheck_q
.Lloop_keys:
	# Process key at r15
	mov (%r15), %rax   # key value
	# Binary search for lower_bound of %rax in sorted[0..n)
	# lo = 0, hi = n
	mov $0, %rcx
	mov %r12, %rdx
	
.Lbinary_search:
	# while lo < hi
	cmp %rdx, %rcx
	je .Lfound
	# mid = lo + (hi - lo) / 2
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
	jmp .Lcheck_lohi
.Lgo_right:
	add $1, %rdx
	mov %rdx, %rcx
	jmp .Lbinary_search
.Lcheck_lohi:
	cmp %rdx, %rcx
	jne .Lbinary_search
.Lfound:
	# %rcx is the answer (lo)
	mov %rcx, (%rbx)
	# Advance to next key
	add $8, %r15
	add $8, %rbx
.Lcheck_q:
	dec %r14
	jne .Lloop_keys
	
	# epilogue
	leave
	ret

	.size lower_bound, .-lower_bound

	.section .note.GNU-stack, "", @progbits
