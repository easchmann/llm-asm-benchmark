	.text
	.globl histogram
	.type histogram, @function

histogram:
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = data
	#   %rdx = nbins
	#   %rcx = hist

	push %rbx
	push %r12
	push %r13
	push %r14

	mov %rdi, %r12        # r12 = n
	mov %rsi, %r13        # r13 = data
	mov %rdx, %r14        # r14 = nbins
	# %rcx = hist (keep in rcx)

	# --- Zero out hist[0 .. nbins-1] ---
	xor %rax, %rax
	mov %r14, %rbx
.Lzero:
	test %rbx, %rbx
	jle .Lzero_done
	dec %rbx
	mov %rax, (%rcx, %rbx, 8)
	jmp .Lzero
.Lzero_done:

	# --- Main loop: for (i = 0; i < n; i++) hist[data[i]]++; ---
	xor %rbx, %rbx        # rbx = i
.Lloop:
	cmp %r12, %rbx
	jge .Ldone
	mov (%r13, %rbx, 8), %r11   # r11 = data[i]
	incq (%rcx, %r11, 8)        # hist[data[i]]++
	inc %rbx
	jmp .Lloop

.Ldone:
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size histogram, .-histogram
