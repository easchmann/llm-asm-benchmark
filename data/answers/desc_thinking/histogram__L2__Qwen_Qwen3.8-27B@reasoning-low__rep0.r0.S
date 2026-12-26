	.globl histogram
	.text
	.type histogram, @function

histogram:
	# System V AMD64 ABI:
	# rdi = n
	# rsi = data (const long *)
	# rdx = nbins
	# rcx = hist (long *)

	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rsi		# r12 = data
	mov	r13, rcx		# r13 = hist
	mov	r14, rdi		# r14 = n
	mov	r15, rdx		# r15 = nbins

	# ---- Zero out hist (nbins * 8 bytes) ----
	xorps	xmm0, xmm0

	mov	rax, r15
	shl	rax, 3		# rax = total bytes = nbins * 8
	shr	rax, 4		# rax = number of 16-byte chunks

	mov	rbx, r13
.Lzero16:
	test	rax, rax
	jle	.Lzero16_done
	movdqu	(rbx), xmm0
	add	rbx, $16
	dec	rax
	jmp	.Lzero16
.Lzero16_done:

	# Zero remaining bytes (0 or 8)
	mov	rax, r15
	shl	rax, 3
	and	rax, $15

.Lzero_tail:
	test	rax, rax
	jle	.Lmain
	movq	$0, (rbx)
	add	rbx, $8
	sub	rax, $8
	jmp	.Lzero_tail

	# ---- Main loop: accumulate histogram ----
.Lmain:
	xor	eax, eax		# i = 0
	mov	rcx, r14
	shr	rcx, 2		# rcx = n / 4

.Lbody:
	test	rcx, rcx
	jle	.Ltail
	movq	(r12, rax, 8), rbx
	addq	$1, (r13, rbx, 8)
	movq	8(r12, rax, 8), rbx
	addq	$1, (r13, rbx, 8)
	movq	16(r12, rax, 8), rbx
	addq	$1, (r13, rbx, 8)
	movq	24(r12, rax, 8), rbx
	addq	$1, (r13, rbx, 8)
	add	rax, $4
	dec	rcx
	jmp	.Lbody

.Ltail:
	mov	rcx, r14
	and	rcx, $3		# rcx = n % 4

.Ltail_loop:
	test	rcx, rcx
	jle	.Ldone
	movq	(r12, rax, 8), rbx
	addq	$1, (r13, rbx, 8)
	inc	rax
	dec	rcx
	jmp	.Ltail_loop

.Ldone:
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	ret

	.size histogram, .-histogram
