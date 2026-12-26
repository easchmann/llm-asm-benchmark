	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movl $0, %eax  # just in case, but not needed for this function

.Louter_loop:
	cmpq $0, %rdx
	je .Ldone
	# Load current key
	movq (%rcx), %r10
	# Binary search: lo = 0, hi = n
	movq $0, %r11          # lo
	movq %rdi, %rax        # hi = n
.Lbinary_search:
	cmpq %rax, %r11         # if lo >= hi, exit
	je .Lsearch_done
	# mid = (lo + hi) >> 1
	movq %r11, %r9
	addq %rax, %r9
	shrq $1, %r9
	# Compare sorted[mid] with key
	movq (%rsi, %r9, 8), %r11  # r11 = sorted[mid]
	cmpq %r10, %r11            # compare sorted[mid] with key
	# If sorted[mid] < key, then lo = mid + 1
	jl .Lgo_left
	# else hi = mid
	movq %r9, %rax
	jmp .Lbinary_search
.Lgo_left:
	# lo = mid + 1
	movq %r9, %r11
	incl %r11
	jmp .Lbinary_search
.Lsearch_done:
	# Store lo (which is in r11) to idx
	movq %r11, (%r8)
	# Advance
	addq $8, %rcx
	addq $8, %r8
	decq %rdx
	jmp .Louter_loop
.Ldone:
	ret
	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
