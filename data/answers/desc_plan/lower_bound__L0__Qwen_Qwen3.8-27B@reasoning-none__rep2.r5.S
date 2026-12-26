	.section .text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V ABI:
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

	movq %rsp, %rbp

	# Map arguments
	movq %rdi, %r12    # %r12 = n
	movq %rsi, %r13    # %r13 = sorted
	movq %rcx, %r15    # %r15 = keys
	movq %r8,  %r14    # %r14 = idx
	movq %rdx, %rax    # %rax = q (loop bound for outer loop)

	movq $0, %rbx      # %rbx = t (outer loop counter)

.Louter_loop:
	cmpq %rax, %rbx
	jge .Ldone

	# Load key: keys[t]
	movq (%r15, %rbx, 8), %rsi    # %rsi = keys[t]

	# Binary search initialization
	xorl %edi, %edi                # lo = 0
	movq %r12, %r9                 # hi = n  (using %r9 to avoid clobbering %rax)

.Linner_loop:
	cmpq %r9, %rdi                 # lo < hi ?
	jge .Lsearch_done

	# mid = lo + ((hi - lo) >> 1)
	# %rdi = lo, %r9 = hi
	movq %r9, %r10                 # %r10 = hi
	subq %rdi, %r10                # %r10 = hi - lo
	sarq $1, %r10                  # %r10 = (hi - lo) / 2
	addq %rdi, %r10                # %r10 = mid

	# Load sorted[mid]
	leaq (%r13, %r10, 8), %r11
	movq (%r11), %rcx              # %rcx = sorted[mid]

	# Compare sorted[mid] < keys[t]
	cmpq %rsi, %rcx
	jl .Lgo_right

	# sorted[mid] >= keys[t], so hi = mid
	movq %r10, %r9                 # hi = mid
	jmp .Linner_loop

.Lgo_right:
	# sorted[mid] < keys[t], so lo = mid + 1
	incq %r10                      # %r10 = mid + 1
	movq %r10, %rdi                # lo = mid + 1
	jmp .Linner_loop

.Lsearch_done:
	# lo is the answer
	movq %rdi, (%r14, %rbx, 8)     # idx[t] = lo

	# Next element
	incq %rbx
	jmp .Louter_loop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size lower_bound, .-lower_bound
