	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V x86-64 calling convention:
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rdi, %r14   # r14 = n
	movq %rsi, %r12   # r12 = sorted
	movq %rdx, %r15   # r15 = q
	movq %rcx, %r13   # r13 = keys
	movq %r8, %r11    # r11 = idx

	# Check if q == 0
	cmpq $0, %r15
	je .Lend

	# Check if n == 0
	cmpq $0, %r14
	je .Lall_n

.Lloop:
	# Process each key
	movq %r15, %rax
	# We'll iterate over keys using %rax as counter

	movq $0, %rbx       # rbx = current key index
	jmp .Lkey_loop

.Lkey_loop:
	# Load key
	movq (%r13, %rbx, 8), %rcx  # rcx = key value

	# Binary search in sorted[0..n)
	movq $0, %rdi       # lo = 0
	movq %r14, %rsi     # hi = n

	# Binary search: find first index where sorted[idx] >= key
	# Invariant: sorted[lo] >= key is false for lo, sorted[hi] >= key is true for hi
	# We want the smallest index i such that sorted[i] >= key
	# lo starts at 0, hi starts at n
	# While lo < hi:
	#   mid = (lo + hi) / 2
	#   if sorted[mid] < key: lo = mid + 1
	#   else: hi = mid
	# Result: lo == hi == answer

	cmpq %rdi, %rsi
	jge .Lsearch_done

.Lsearch_iter:
	# mid = (lo + hi) >> 1
	movq %rdi, %rax
	addq %rsi, %rax
	shrq $1, %rax
	movq %rax, %rdx  # rdx = mid

	# Compare sorted[mid] with key
	movq (%r12, %rdx, 8), %rax  # rax = sorted[mid]
	cmpq %rcx, %rax              # compare sorted[mid] with key
	# if sorted[mid] < key, then lo = mid + 1
	# else hi = mid
	jl .Lgo_lo
	movq %rax, %rsi  # hi = mid
	jmp .Lcheck_done

.Lgo_lo:
	addq $1, %rdx    # mid + 1
	movq %rdx, %rdi  # lo = mid + 1

.Lcheck_done:
	cmpq %rdi, %rsi
	jl .Lsearch_iter

.Lsearch_done:
	# Result is in %rdi
	movq %rdi, (%r11, %rbx, 8)  # idx[key_idx] = result

	# Next key
	addq $1, %rbx
	cmpq %r15, %rbx
	jl .Lkey_loop

	jmp .Lend

.Lall_n:
	# All answers are n
	movq $0, %rbx
.Lall_n_loop:
	movq %r14, (%r11, %rbx, 8)
	addq $1, %rbx
	cmpq %r15, %rbx
	jl .Lall_n_loop
	jmp .Lend

.Lend:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size lower_bound, .-lower_bound
