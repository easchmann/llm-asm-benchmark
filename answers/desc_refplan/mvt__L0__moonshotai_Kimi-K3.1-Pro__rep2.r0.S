	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	# r10 = current row, r9 = pointer to that row of A.
	xorl	%r10d, %r10d

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2       # Four dot-product accumulators.
	vbroadcastsd (%r8,%r10,8), %ymm3   # y_2[current row].
	xorl	%r11d, %r11d               # j = 0.

.Lvector_loop:
	cmpq	%rax, %r11
	jge	.Lvector_done

	# Load A[row][j..j+3] and accumulate A[row][j] * y_1[j].
	vmovupd	(%r9,%r11,8), %ymm4
	vmovupd	(%rcx,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	# Add this row's contribution to x2[j..j+3].
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%rdx,%r11,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)

	addq	$4, %r11
	jmp	.Lvector_loop

.Lvector_done:
	# Reduce ymm2 to one scalar in the low element of xmm2.
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd $1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lrow_done

	vmovsd	(%r9,%r11,8), %xmm4        # A[row][j].

	# Accumulate the remainder of the x1 dot product.
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	# Add this row's contribution to x2[j].
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)

	incq	%r11
	jmp	.Lscalar_loop

.Lrow_done:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9           # Advance by 8*n bytes.
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
