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

	# Save callee-saved registers we'll use
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12   # n
	mov %rsi, %r13   # sorted
	mov %rdx, %r14   # q
	mov %rcx, %r15   # keys

	xor %rax, %rax   # t = 0

.Louter_loop:
	cmp %r14, %rax
	jge .Ldone

	# t is in %rax
	# keys[t]
	mov (%r15,%rax,8), %r11   # r11 = keys[t]

	# lo = 0, hi = n
	xor %rbx, %rbx
	mov %r12, %r10  # hi = n

.Linner_loop:
	cmp %r10, %rbx  # lo < hi ?
	jge .Lstore_idx

	# mid = lo + (hi - lo) / 2
	# (hi - lo) is (r10 - rbx)
	mov %r10, %r9   # r9 = hi
	sub %rbx, %r9   # r9 = hi - lo
	shr $1, %r9     # r9 = (hi - lo) / 2
	add %rbx, %r9   # r9 = mid (lo + (hi-lo)/2)
	
	# sorted[mid]
	mov (%r13,%r9,8), %r10  # r10 = sorted[mid]
	
	# if sorted[mid] < keys[t] -> lo = mid + 1, else hi = mid
	# We want to check: sorted[mid] < keys[t]
	# cmp %r11, %r10 => r10 - r11 = sorted[mid] - keys[t]
	# If sorted[mid] < keys[t], the result is negative (signed), so we jump if less
	cmp %r11, %r10
	jl .Llo_update  # if sorted[mid] < keys[t], lo = mid + 1

	# else: hi = mid
	# r9 currently holds mid
	mov %r9, %r10   # hi = mid
	jmp .Linner_loop

.Llo_update:
	# lo = mid + 1
	mov %r9, %rbx   # lo = mid
	inc %rbx        # lo = mid + 1
	jmp .Linner_loop

.Lstore_idx:
	# idx[t] = lo (rbx)
	mov %rbx, (%r8,%rax,8)
	
	# t++
	inc %rax
	jmp .Louter_loop

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size lower_bound, .-lower_bound
