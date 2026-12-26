	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V ABI):
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	movq $0, %rax         # t = 0

.Louter_loop:
	cmpq %rdx, %rax
	jge .Ldone             # if t >= q, done

	# Load key = keys[t]
	movq (%rcx, %rax, 8), %r11

	# Initialize binary search bounds
	movq $0, %r10          # lo = 0
	movq %rdi, %r9         # hi = n

.Linner_loop:
	cmpq %r9, %r10
	jge .Linner_done       # if lo >= hi, exit inner loop

	# mid = lo + (hi - lo) / 2
	movq %r9, %rdi
	subq %r10, %rdi        # %rdi = hi - lo
	shrq $1, %rdi          # %rdi = (hi - lo) / 2
	addq %r10, %rdi        # %rdi = mid

	# Compare sorted[mid] with key
	cmpq (%rsi, %rdi, 8), %r11
	jl .Llo_is_mid_plus1   # if sorted[mid] < key, lo = mid + 1

	# hi = mid
	movq %rdi, %r9
	jmp .Linner_loop

.Llo_is_mid_plus1:
	# lo = mid + 1
	addq $1, %rdi
	movq %rdi, %r10
	jmp .Linner_loop

.Linner_done:
	# idx[t] = lo
	movq %r10, (%r8, %rax, 8)

	# t++
	incq %rax
	jmp .Louter_loop

.Ldone:
	ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
