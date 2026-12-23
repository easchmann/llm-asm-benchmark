	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx
	# %r9  = not used (varargs placeholder)

	# System V ABI: first 6 integer args in %rdi, %rsi, %rdx, %rcx, %r8, %r9
	# We need to save callee-saved regs we use: %rbx, %r12, %r13, %r14, %r15, %rbp, %r12-r15
	# Let's save some callee-saved registers.

	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Save arguments to callee-saved regs for convenience
	movq    %rdi, %r14    # n
	movq    %rsi, %r12    # sorted
	movq    %rdx, %r13    # q
	movq    %rcx, %r15    # keys
	movq    %r8,  %rbx     # idx

	# If n == 0, all answers are 0. But n >= 1 per spec. Still handle for safety? Spec says n >= 1.
	# If q == 0, nothing to do.

	# Loop over each query t from 0 to q-1
	# We'll use %rcx as loop counter (t), but we saved keys in %r15
	# Actually, let's use a register for the loop index.
	
	# Let's use %r10, %r11, %r12... but %r12 is sorted. Let me plan registers:
	# %r14 = n
	# %r12 = sorted (base pointer)
	# %r13 = q
	# %r15 = keys (base pointer)
	# %rbx = idx (base pointer)
	# 
	# Loop variables:
	# t: use %rcx (it's caller-saved, but we're in the function, and we already read it)
	#   Actually %rcx was keys originally, now in %r15. %rcx is free.
	# low: use %rdx? No, %rdx was q, now in %r13. %rdx is free.
	# high: use %rdi? %rdi was n, now in %r14. %rdi is free.
	# key: use %rax or another.

	# Let me use:
	# %rcx = t (query index, 0-based)
	# %rdx = low (binary search lower bound)
	# %rdi = high (binary search upper bound)
	# %rax = key (current query value)
	# %rbx = idx (base)
	# %r12 = sorted (base)
	# %r14 = n
	# %r13 = q
	# %r15 = keys (base)

	# Check if q == 0
	cmpq    $0, %r13
	je      .Ldone

	movq    $0, %rcx       # t = 0

.Lquery_loop:
	# For each query, perform binary search
	# key = keys[t]
	movq    (%r15,%rcx,8), %rax   # %rax = keys[t]

	# Binary search for lower_bound of %rax in sorted[0..n)
	# low = 0, high = n
	movq    $0, %rdx       # low
	movq    %r14, %rdi     # high = n

	# If n == 0, result is 0. But n >= 1.
	# Binary search: while (low < high) { mid = (low+high)/2; if (sorted[mid] < key) low = mid+1; else high = mid; }
	# We need to handle n carefully.

.Lbs_check:
	cmpq    %rdi, %rdx     # if low >= high, done
	jge     .Lbs_done

	# mid = (low + high) / 2
	# Since low and high are non-negative and low < high, (low+high) < 2*n, safe
	movq    %rdx, %r10     # temp
	addq    %rdi, %r10     # r10 = low + high
	shrq    $1, %r10       # r10 = (low+high)/2 = mid

	# sorted[mid]
	movq    (%r12,%r10,8), %r11   # %r11 = sorted[mid]

	# if (sorted[mid] < key) then low = mid+1, else high = mid
	cmpq    %rax, %r11
	jge     .Lbs_high      # if sorted[mid] >= key, go to .Lbs_high (high = mid)
	addq    $1, %rdx       # low = mid + 1
	jmp     .Lbs_check

.Lbs_high:
	movq    %r10, %rdi     # high = mid
	jmp     .Lbs_check

.Lbs_done:
	# result = low = %rdx
	movq    %rdx, (%rbx,%rcx,8)   # idx[t] = low

	# Next query
	addq    $1, %rcx
	cmpq    %r13, %rcx
	jl      .Lquery_loop

.Ldone:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size lower_bound, .-lower_bound
