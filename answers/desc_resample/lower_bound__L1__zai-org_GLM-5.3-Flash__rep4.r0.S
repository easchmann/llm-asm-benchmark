# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t: idx[t] = smallest i in 0..n with (i == n || sorted[i] >= keys[t]).
#
# Register map (call frame):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# Working registers:
#   rbx = query index t        (callee-saved)
#   r12 = q                    (callee-saved)
#   r10 = current lo index i
#   r11 = current search length
#   r9  = current key keys[t]
#   rax, rdx = scratch

	.text
	.globl lower_bound
lower_bound:
	push	%rbx
	push	%r12

	xor	%ebx, %ebx			# t = 0
	mov	%rdx, %r12			# r12 = q

.Lquery_loop:
	cmp	%r12, %rbx
	jge	.Ldone

	mov	(%rcx,%rbx,8), %r9		# r9 = keys[t]
	xor	%r10d, %r10d			# i = 0
	mov	%rdi, %r11			# len = n

.Lbsearch:
	test	%r11, %r11
	jz	.Lstore

	mov	%r11, %rax
	shr	%rax, 1				# rax = half = len / 2
	mov	%r10, %rdx
	add	%rax, %rdx			# rdx = i + half

	cmp	%r9, (%rsi,%rdx,8)		# compare sorted[i+half] with key
	jl	.Lgo_right

	# sorted[i+half] >= key : keep left half
	mov	%rax, %r11			# len = half
	jmp	.Lbsearch

.Lgo_right:
	# sorted[i+half] < key : discard left half
	add	%rax, %r10
	inc	%r10				# i += half + 1
	sub	%rax, %r11
	dec	%r11				# len -= half + 1
	jmp	.Lbsearch

.Lstore:
	mov	%r10, (%r8,%rbx,8)		# idx[t] = i
	inc	%rbx
	jmp	.Lquery_loop

.Ldone:
	pop	%r12
	pop	%rbx
	ret

	.section	.note.GNU-stack,"",@progbits
