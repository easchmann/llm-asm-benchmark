	.text
	.globl histogram
	.type histogram, @function

histogram:
	# System V ABI:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	push %rbp
	mov %rsp, %rbp
	sub $40, %rsp

	# Save callee-saved registers we'll use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	# Map arguments to registers
	mov %rcx, %r12     # r12 = hist
	mov %rsi, %r13     # r13 = data
	mov %rdi, %r14     # r14 = n
	mov %rdx, %r15     # r15 = nbins

	# Clear hist[0..nbins-1]
	# Use a loop to zero each element
	movq $0, %rbx
	jmp .clear_loop_check
.clear_loop_clear:
	movq $0, (%r12,%rbx,8)
	incq %rbx
.clear_loop_check:
	cmpq %r15, %rbx
	jl .clear_loop_clear

	# Main loop: for i in 0..n-1: hist[data[i]]++
	movq $0, %rbx
	jmp .main_loop_check
.main_loop:
	movq (%r13,%rbx,8), %rax   # rax = data[i]
	movq (%r12,%rax,8), %rcx   # rcx = hist[data[i]]
	incq %rcx
	movq %rcx, (%r12,%rax,8)   # hist[data[i]] = rcx
	incq %rbx
.main_loop_check:
	cmpq %r14, %rbx
	jl .main_loop

	# Restore callee-saved registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx

	leave
	ret

	.size histogram, .-histogram
