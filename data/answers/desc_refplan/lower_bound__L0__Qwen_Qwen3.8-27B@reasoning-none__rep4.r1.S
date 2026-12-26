	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments:
	#   rdi = n
	#   rsi = sorted
	#   rdx = q
	#   rcx = keys
	#   r8  = idx

	# Use:
	#   rdx = remaining keys count
	#   rcx = pointer to current key (keys + t)
	#   r8  = pointer to current idx slot (idx + t)
	#   rsi = sorted (unchanged)
	#   rdi = n (unchanged)
	#
	# Inside binary search:
	#   r11 = lo
	#   rax = hi
	#   r9  = mid
	#   r10 = key

.Louter_loop:
	testq %rdx, %rdx
	jle .Ldone

	# Load current key
	movq (%rcx), %r10

	# lo = 0, hi = n
	movq $0, %r11
	movq %rdi, %rax

.Linner_loop:
	cmpq %rax, %r11
	jge .Linner_done

	# mid = lo + ((hi - lo) >> 1)
	# Compute (hi - lo) / 2
	movq %rax, %r9
	subq %r11, %r9
	sarq $1, %r9
	addq %r11, %r9

	# Load sorted[mid]
	# address = rsi + 8 * mid
	leaq (%rsi, %r9, 8), %rax
	movq (%rax), %rax

	# Compare sorted[mid] with key (r10)
	cmpq %r10, %rax
	jl .Lgo_lo   # if sorted[mid] < key, go to lo = mid + 1

	# else hi = mid
	movq %r9, %rax
	jmp .Linner_loop

.Lgo_lo:
	# lo = mid + 1
	movq %r9, %r11
	incl %r11
	jmp .Linner_loop

.Linner_done:
	# idx[t] = lo
	movq %r11, (%r8)

	# Advance pointers
	addq $8, %rcx
	addq $8, %r8
	decl %rdx
	jmp .Louter_loop

.Ldone:
	ret

	.size lower_bound, .-lower_bound
