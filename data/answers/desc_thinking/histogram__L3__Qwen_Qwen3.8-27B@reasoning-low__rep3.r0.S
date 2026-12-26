	.globl histogram
	.text

histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	push   rbp
	push   r12
	push   r13
	push   r14
	push   r15

	# --- Phase 1: zero hist[0 .. nbins-1] ---
	mov    r12, rcx          # r12 = hist base
	mov    r13, rdx          # r13 = nbins

	vpxor  ymm0, ymm0, ymm0  # ymm0 = 0

	# Bulk zero in 64-byte (8 long) chunks
	mov    r14, r13
	shr    r14, 3
	mov    r15, r12

.Lzero_bulk:
	test   r14, r14
	jle    .Lzero_tail
	vmovdqu (%r15), ymm0
	vmovdqu 32(%r15), ymm0
	add    r15, 64
	dec    r14
	jmp    .Lzero_bulk

.Lzero_tail:
	# Zero remaining (nbins & 7) longs
	mov    r14, r13
	and    r14, 7
.Lzero_tail_loop:
	test   r14, r14
	jle    .Lcount
	movq   (%r15), 0
	add    r15, 8
	dec    r14
	jmp    .Lzero_tail_loop

	# --- Phase 2: for i in 0..n-1: hist[data[i]]++ ---
	mov    r14, rdi          # r14 = n (remaining iterations)
	mov    r15, rsi          # r15 = data pointer

.Lcount:
	test   r14, r14
	jle    .Ldone
	mov    rax, (%r15)       # rax = data[i]
	add    r15, 8
	dec    r14
	mov    r11, (%rcx,%rax,8)  # r11 = hist[rax]
	inc    r11
	mov    (%rcx,%rax,8), r11  # hist[rax] = r11
	jmp    .Lcount

.Ldone:
	vzeroupper
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbp
	ret
