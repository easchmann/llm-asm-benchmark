	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	// Arguments:
	// rdi = n
	// rsi = sorted
	// rdx = q
	// rcx = keys
	// r8  = idx

	// Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13

.Lscalar_loop_start:
	// rbx = n
	movq	%rdi, %rbx
	movq	%rdx, %r12 // r12 = q

.Lscalar_loop:
	cmpq	$0, %r12
	je	.Ldone

	// Load key
	movq	(%rcx), %rax				// rax = keys[t]

	// lo = 0, hi = n
	xorq	%rdi, %rdi				// rdi = lo
	movq	%rbx, %r11				// r11 = hi

.Lscalar_inner_loop:
	// while lo < hi
	cmpq	%r11, %rdi
	je	.Lscalar_inner_done

	// t := (lo + hi) >> 1
	leaq	(%rdi, %r11), %r9			// r9 = lo + hi
	shrq	$1, %r9				// r9 = (lo + hi) >> 1

	// sorted[t]
	movq	(%rsi, %r9, 8), %r10			// r10 = sorted[t]

	// if sorted[t] < keys[t] then lo = t + 1 else hi = t
	cmpq	%rax, %r10
	jge	.Lscalar_update_hi

	leaq	1(%r9), %rdi				// lo = t + 1
	jmp	.Lscalar_inner_loop

.Lscalar_update_hi:
	movq	%r9, %r11				// hi = t
	jmp	.Lscalar_inner_loop

.Lscalar_inner_done:
	// store idx[t] = lo
	movq	%rdi, (%r8)

	// advance pointers
	addq	$8, %rcx				// keys
	addq	$8, %r8				// idx
	decq	%r12
	jmp	.Lscalar_loop

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
