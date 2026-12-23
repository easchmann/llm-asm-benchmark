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
	sub $40, %rsp          # 5 * 8 = 40 bytes for local spill area

	mov %rcx, -40(%rbp)   # spill hist
	mov %r12d, %r12d      # (no-op, just for clarity)
	movq $0, -32(%rbp)    # count = 0

	# Clear hist[0..nbins-1] using a loop
	# Use memset-style zeroing
	mov %rdx, %rax         # rax = nbins
	shl $3, %rax           # rax = nbins * 8 (bytes)
	mov %rcx, %rdi         # rdi = hist
	mov $0, %eax           # clear eax (we'll use x8d for size)
	# Actually, let's just loop
	mov %rdx, %rcx         # rcx = nbins (iterator)
	mov %r9, %r9           # hist is in rcx originally, but we saved it. Wait, rcx was overwritten.
	# Let me re-examine the registers:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist
	# We need to preserve hist. Let's use a different approach.

	# Restore: I need to be more careful.
	# Let me restart the register usage plan:
	# On entry: rdi=n, rsi=data, rdx=nbins, rcx=hist
	# Call-saved regs available: rbx, rbp, r12-r15
	# Let's use:
	# r12 = hist
	# r13 = data
	# r14 = n
	# r15 = nbins
	# rbx = i (iterator)

	mov %rcx, %r12         # r12 = hist
	mov %rsi, %r13         # r13 = data
	mov %rdi, %r14         # r14 = n
	mov %rdx, %r15         # r15 = nbins

	# Clear hist: for i in 0..nbins-1: hist[i] = 0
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

	add $40, %rsp
	pop %rbp
	ret

	.size histogram, .-histogram
