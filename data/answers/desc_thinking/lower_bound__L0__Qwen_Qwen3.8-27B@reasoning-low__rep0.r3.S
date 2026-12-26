	.code64
	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rsi, %r12      # r12 = sorted
	movq %rcx, %r13      # r13 = keys
	movq %r8, %r14       # r14 = idx
	movq %rdi, %r15      # r15 = n
	movq %rdx, %rbp      # rbp = q

	movq $0, %rbx        # t = 0

.outer_loop:
	cmpq %rbp, %rbx
	jge .done

	movq $0, %rdi        # lo = 0
	movq %r15, %rsi      # hi = n
	movq (%r13, %rbx, 8), %rax  # key = keys[t]

.inner_loop:
	cmpq %rsi, %rdi      # lo >= hi?
	jge .inner_done

	movq %rsi, %rdx      # rdx = hi
	subq %rdi, %rdx      # rdx = hi - lo
	shrq $1, %rdx        # rdx = (hi - lo) / 2
	addq %rdi, %rdx      # rdx = mid = lo + (hi - lo) / 2

	cmpq (%r12, %rdx, 8), %rax  # key - sorted[mid]
	jg .go_lo               # if key > sorted[mid], i.e. sorted[mid] < key

	movq %rdx, %rsi      # hi = mid
	jmp .inner_loop

.go_lo:
	incq %rdx
	movq %rdx, %rdi      # lo = mid + 1
	jmp .inner_loop

.inner_done:
	movq %rdi, (%r14, %rbx, 8)  # idx[t] = lo
	incq %rbx
	jmp .outer_loop

.done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
