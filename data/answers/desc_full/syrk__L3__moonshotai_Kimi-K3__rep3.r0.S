	.text
	.p2align 4
	.globl syrk
	.type syrk, @function
syrk:
	testq %rdi, %rdi
	jle .Lsyrk_early_ret
	testq %rsi, %rsi
	jle .Lsyrk_early_ret

	pushq %rbx
	pushq %r12
	pushq %r13

	movq %rsi, %r12
	andq $-4, %r12
	shlq $3, %r12			# r12 = (m & ~3) * 8
	movq %rsi, %r13
	shlq $3, %r13			# r13 = m * 8

	xorl %r11d, %r11d		# i = 0
	movq %rcx, %r8			# r8  = &A[i][0]
	movq %rdx, %r9			# r9  = &C[i][0]

.Lsyrk_i:
	cmpq %rdi, %r11
	jge .Lsyrk_done

	xorl %eax, %eax			# j = 0
	movq %rcx, %r10			# r10 = &A[j][0]

	.p2align 4
.Lsyrk_j:
	vxorpd %ymm8, %ymm8, %ymm8
	xorl %ebx, %ebx			# byte offset in rows

	.p2align 4
.Lsyrk_k4:
	cmpq %r12, %rbx
	jae .Lsyrk_k4_done
	vmovupd (%r8,%rbx), %ymm9
	vmovupd (%r10,%rbx), %ymm10
	vmulpd %ymm10, %ymm9, %ymm9
	vaddpd %ymm9, %ymm8, %ymm8
	addq $32, %rbx
	jmp .Lsyrk_k4

.Lsyrk_k4_done:
	vextractf128 $1, %ymm8, %xmm10
	vaddpd %xmm10, %xmm8, %xmm8
	vunpckhpd %xmm8, %xmm8, %xmm10
	vaddsd %xmm10, %xmm8, %xmm8

.Lsyrk_ktail:
	cmpq %r13, %rbx
	jae .Lsyrk_ktail_done
	vmovsd (%r8,%rbx), %xmm9
	vmulsd (%r10,%rbx), %xmm9, %xmm9
	vaddsd %xmm9, %xmm8, %xmm8
	addq $8, %rbx
	jmp .Lsyrk_ktail

.Lsyrk_ktail_done:
	vmulsd %xmm0, %xmm8, %xmm8	# alpha * dot(A[i], A[j])
	vmovsd (%r9,%rax,8), %xmm9
	vmulsd %xmm1, %xmm9, %xmm9	# beta * C[i][j]
	vaddsd %xmm9, %xmm8, %xmm8
	vmovsd %xmm8, (%r9,%rax,8)

	incq %rax
	addq %r13, %r10			# &A[j][0] += m
	cmpq %r11, %rax
	jle .Lsyrk_j				# while j <= i

	incq %r11
	addq %r13, %r8			# &A[i][0] += m
	leaq (%r9,%rdi,8), %r9		# &C[i][0] += n
	jmp .Lsyrk_i

.Lsyrk_done:
	popq %r13
	popq %r12
	popq %rbx
	vzeroupper
	ret

.Lsyrk_early_ret:
	ret

	.size syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
