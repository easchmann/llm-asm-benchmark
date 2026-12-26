	.globl histogram
	.type histogram, @function

histogram:
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12      # r12 = n
	movq %rsi, %r13      # r13 = data
	movq %rdx, %r14      # r14 = nbins
	movq %rcx, %r15      # r15 = hist

	# --- Zero out hist (nbins longs) ---
	xorl %eax, %eax
	movq %r15, %rdi
	movq %r14, %rcx
	rep stosq

	# --- Split n into main (multiple of 4) + remainder ---
	movq %r12, %rax
	movq %rax, %rcx
	andq $3, %rcx         # rcx = n % 4
	subq %rcx, %rax       # rax = n - (n % 4)
	shrq $2, %rax         # rax = number of 4-element groups

	# --- Main loop: unroll by 4 ---
.loop4:
	testq %rax, %rax
	jz .tail_start

	movq (%r13), %r8
	incq (%r15,%r8,8)
	movq 8(%r13), %r9
	incq (%r15,%r9,8)
	movq 16(%r13), %r10
	incq (%r15,%r10,8)
	movq 24(%r13), %r11
	incq (%r15,%r11,8)

	addq $32, %r13
	decq %rax
	jmp .loop4

	# --- Tail: process remaining 0-3 elements ---
.tail_start:
.tail_loop:
	testq %rcx, %rcx
	jz .done
	movq (%r13), %r8
	incq (%r15,%r8,8)
	addq $8, %r13
	decq %rcx
	jmp .tail_loop

.done:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret

	.size histogram, .-histogram
