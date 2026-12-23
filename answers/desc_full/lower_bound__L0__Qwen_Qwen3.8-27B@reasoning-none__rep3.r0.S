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
	mov %r12, %r10  # hi = n (we'll use r10 for hi temporarily... but r10 isn't callee saved, let's use registers carefully)
	# Let's use: rbx = lo, r10 = hi, r11 = key value

.Linner_loop:
	cmp %r10, %rbx  # lo < hi ?
	jge .Lstore_idx

	# mid = lo + (hi - lo) / 2
	# (hi - lo) is (r10 - rbx)
	sub %rbx, %r10   # r10 = hi - lo
	shr $1, %r10    # r10 = (hi - lo) / 2
	add %rbx, %r10  # r10 = mid (lo + (hi-lo)/2)
	
	# sorted[mid]
	mov (%r13,%r10,8), %r9   # r9 = sorted[mid]
	
	# if sorted[mid] < keys[t] -> lo = mid + 1, else hi = mid
	cmp %r11, %r9   # sorted[mid] < keys[t]?
	# Note: cmp src, dst does dst - src, so cmp %r11, %r9 does r9 - r11 = sorted[mid] - keys[t]
	# If sorted[mid] < keys[t], then r9 - r11 < 0, so sign flag set (assuming no overflow issues, but these are longs)
	# Actually let's be careful: we want sorted[mid] < keys[t]
	# If we do: cmp %r11, %r9  => r9 - r11
	# If r9 < r11 (both signed), the result is negative, SF=1 (for values in range where OF=0 or we just check sign)
	# For signed comparison, we should use jl (jump if less, signed)
	jl .Llo_update  # if sorted[mid] < keys[t], lo = mid + 1

	# else: hi = mid
	mov %r10, %r10  # r10 is already mid, so hi = r10 (no change needed, r10 = mid)
	# But we need to restore hi properly. Actually r10 currently holds mid.
	# So hi = mid means r10 = r10, which is fine.
	jmp .Linner_loop

.Llo_update:
	# lo = mid + 1
	add $1, %r10    # r10 = mid + 1
	mov %r10, %rbx  # lo = mid + 1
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
