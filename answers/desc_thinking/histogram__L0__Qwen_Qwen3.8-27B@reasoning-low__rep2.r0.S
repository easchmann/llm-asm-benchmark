	.text
	.globl histogram
	.type histogram, @function

histogram:
	# System V x86-64 calling convention:
	#   rdi = n
	#   rsi = data
	#   rdx = nbins
	#   rcx = hist

	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12       # r12 = n
	mov %rsi, %r13       # r13 = data
	mov %rdx, %r14       # r14 = nbins
	mov %rcx, %r15       # r15 = hist

	# --- Zero out hist[0 .. nbins-1] using rep stosq ---
	mov %r15, %rdi
	mov %r14, %rcx
	xor %rax, %rax
	rep stosq

	# --- Main histogram loop (4x unrolled) ---
	# r12 = n, r13 = data, r15 = hist

	# r10 = largest multiple of 4 that is <= n
	mov %r12, %r10
	andq $-4, %r10

	xor %rax, %rax       # rax = index

.Lmain_loop:
	cmp %rax, %r10
	jge .Ltail

	# Load 4 consecutive data values
	mov  0(%r13, %rax, 8), %rbx
	mov  8(%r13, %rax, 8), %r11
	mov 16(%r13, %rax, 8), %r8
	mov 24(%r13, %rax, 8), %r9

	# Load corresponding histogram bins
	mov (%r15, %rbx, 8), %rcx
	mov (%r15, %r11, 8), %rdx
	mov (%r15, %r8,  8), %rsi
	mov (%r15, %r9,  8), %rdi

	# Increment
	inc %rcx
	inc %rdx
	inc %rsi
	inc %rdi

	# Store back
	mov %rcx, (%r15, %rbx, 8)
	mov %rdx, (%r15, %r11, 8)
	mov %rsi, (%r15, %r8,  8)
	mov %rdi, (%r15, %r9,  8)

	add $4, %rax
	jmp .Lmain_loop

.Ltail:
	cmp %rax, %r12
	jge .Ldone

	mov (%r13, %rax, 8), %rbx
	mov (%r15, %rbx, 8), %rcx
	inc %rcx
	mov %rcx, (%r15, %rbx, 8)

	inc %rax
	jmp .Ltail

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size histogram, .-histogram
