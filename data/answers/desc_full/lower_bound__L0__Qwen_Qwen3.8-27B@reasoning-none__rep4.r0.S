	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments:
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

	# r14 = q (number of queries)
	# Use a counter in a register
	movq $0, %rax  # t = 0

	# If q == 0, return early (though problem says q >= 1)
	cmpq $0, %r14
	jle .Ldone

.Louter_loop:
	# Process keys[t]
	# Load keys[t]
	movq (%r15, %rax, 8), %rbx  # keys[t]

	# Binary search for lower_bound of rbx in sorted[0..n)
	movq $0, %rcx      # lo = 0
	movq %r12, %rdx   # hi = n

	# If n == 0, lo stays 0. But n >= 1 per problem.
	cmpq %rdx, %rcx
	jge .Lsearch_done  # if lo >= hi, done

.Lsearch_loop:
	# mid = lo + (hi - lo) / 2
	subq %rcx, %rdx   # rdx = hi - lo
	shr $1, %rdx     # rdx = (hi - lo) / 2
	addq %rcx, %rdx  # rdx = mid
	# Now rdx = mid
	# Compare sorted[mid] < keys[t] (i.e., sorted[mid] < rbx)
	movq (%r13, %rdx, 8), %rax  # sorted[mid]
	cmpq %rbx, %rax
	# If sorted[mid] < rbx (rax < rbx), i.e., cmpq sets flags: rax - rbx
	# We want: if sorted[mid] < keys[t], then lo = mid + 1
	# cmpq %rbx, %rax computes rax - rbx
	# If rax < rbx, CF=1 (unsigned borrow), but for signed we need SG (signed less)
	# Actually, cmpq src, dst computes dst - src
	# So cmpq %rbx, %rax computes %rax - %rbx
	# If %rax < %rbx (signed), then SF != OF, so jl is true
	jl .Lsearch_lo_update
	# else: hi = mid
	movq %rdx, %rdx   # already mid
	movq %rdx, %rdx   # hi = mid
	movq %rdx, %rdx
	# Wait, let me restructure

	# Let me redo the search loop more carefully

.Lsearch_loop2:
	movq $0, %rcx      # lo = 0
	movq %r12, %rdx   # hi = n
	cmpq %rdx, %rcx
	jge .Lsearch_done2

.Lloop2:
	# mid = lo + (hi - lo) / 2
	subq %rcx, %rdx   # rdx = hi - lo
	movq %rdx, %r10   # save hi-lo
	shr $1, %r10     # r10 = (hi-lo)/2
	addq %rcx, %r10  # r10 = mid
	movq (%r13, %r10, 8), %r11  # sorted[mid]
	cmpq %rbx, %r11   # r11 - rbx
	jl .Lgo_lo        # if sorted[mid] < rbx, lo = mid + 1
	# else hi = mid
	movq %r10, %rdx   # hi = mid
	# Check if lo < hi
	cmpq %rdx, %rcx
	jl .Lloop2
	jmp .Lsearch_done2

.Lgo_lo:
	addq $1, %r10     # r10 = mid + 1
	movq %r10, %rcx   # lo = mid + 1
	cmpq %rdx, %rcx   # lo < hi?
	jl .Lloop2
	jmp .Lsearch_done2

.Lsearch_done2:
	# lo is in %rcx
	movq %rcx, (%r8, %rax, 8)  # idx[t] = lo

	# Increment t
	addq $1, %rax
	cmpq %r14, %rax
	jl .Louter_loop

	jmp .Ldone

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popl %rbp
	ret

	.size lower_bound, .-lower_bound
