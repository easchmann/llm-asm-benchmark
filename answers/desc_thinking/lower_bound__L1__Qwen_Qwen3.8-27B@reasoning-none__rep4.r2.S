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

	# Save callee-saved registers we will use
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

.Lbs_check:
	cmpq    %rdi, %rdx     # if low >= high, done
	jge     .Lbs_done

	# mid = (low + high) / 2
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
