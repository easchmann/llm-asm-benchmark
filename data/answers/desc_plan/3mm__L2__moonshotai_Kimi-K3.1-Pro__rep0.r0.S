	.text
	.globl	mm3
	.type	mm3, @function

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	# Preserve the runtime dimensions and the E pointer.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8,  %rbx		# nm
	movq	%r9,  -48(%rbp)		# E

	# ------------------------------------------------------------------
	# E = A * B
	# ------------------------------------------------------------------

	# Vector endpoint for rows of length nj.
	movq	%r13, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)

	# B/E row stride and A row stride.
	movq	%r13, %r10
	shlq	$3, %r10
	movq	%r14, %r11
	shlq	$3, %r11

	movq	16(%rbp), %rsi		# current A row
	movq	-48(%rbp), %rdi		# current E row
	movq	24(%rbp), %r9		# B base
	xorl	%eax, %eax		# i = 0

.Lab_outer:
	# Clear the current E row.
	xorl	%edx, %edx
	vxorpd	%ymm0, %ymm0, %ymm0

.Lab_clear_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lab_clear_tail
	vmovupd	%ymm0, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lab_clear_vector

.Lab_clear_tail:
	cmpq	%r13, %rdx
	jge	.Lab_clear_done
	vmovsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lab_clear_tail

.Lab_clear_done:
	movq	%r9, %r8		# current B row
	xorl	%ecx, %ecx		# k = 0

.Lab_reduce:
	vbroadcastsd	(%rsi,%rcx,8), %ymm0
	xorl	%edx, %edx		# j = 0

.Lab_update_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lab_update_tail
	vmovupd	(%r8,%rdx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%rdx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lab_update_vector

.Lab_update_tail:
	cmpq	%r13, %rdx
	jge	.Lab_update_done
	vmovsd	(%r8,%rdx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%rdx,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lab_update_tail

.Lab_update_done:
	incq	%rcx
	addq	%r10, %r8
	cmpq	%r14, %rcx
	jl	.Lab_reduce

	addq	%r11, %rsi		# next A row
	addq	%r10, %rdi		# next E row
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lab_outer

	# ------------------------------------------------------------------
	# F = C * D
	# ------------------------------------------------------------------

	# Vector endpoint for rows of length nl.
	movq	%r15, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)

	# D/F row stride and C row stride.
	movq	%r15, %r10
	shlq	$3, %r10
	movq	%rbx, %r11
	shlq	$3, %r11

	movq	40(%rbp), %rsi		# current C row
	movq	32(%rbp), %rdi		# current F row
	movq	48(%rbp), %r9		# D base
	xorl	%eax, %eax		# j = 0

.Lcd_outer:
	# Clear the current F row.
	xorl	%edx, %edx
	vxorpd	%ymm0, %ymm0, %ymm0

.Lcd_clear_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lcd_clear_tail
	vmovupd	%ymm0, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lcd_clear_vector

.Lcd_clear_tail:
	cmpq	%r15, %rdx
	jge	.Lcd_clear_done
	vmovsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lcd_clear_tail

.Lcd_clear_done:
	movq	%r9, %r8		# current D row
	xorl	%ecx, %ecx		# m = 0

.Lcd_reduce:
	vbroadcastsd	(%rsi,%rcx,8), %ymm0
	xorl	%edx, %edx		# l = 0

.Lcd_update_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lcd_update_tail
	vmovupd	(%r8,%rdx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%rdx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lcd_update_vector

.Lcd_update_tail:
	cmpq	%r15, %rdx
	jge	.Lcd_update_done
	vmovsd	(%r8,%rdx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%rdx,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lcd_update_tail

.Lcd_update_done:
	incq	%rcx
	addq	%r10, %r8
	cmpq	%rbx, %rcx
	jl	.Lcd_reduce

	addq	%r11, %rsi		# next C row
	addq	%r10, %rdi		# next F row
	incq	%rax
	cmpq	%r13, %rax
	jl	.Lcd_outer

	# ------------------------------------------------------------------
	# G = E * F
	# ------------------------------------------------------------------

	# Vector endpoint for rows of length nl.
	movq	%r15, %rax
	andq	$-4, %rax
	movq	%rax, -56(%rbp)

	# F/G row stride and E row stride.
	movq	%r15, %r10
	shlq	$3, %r10
	movq	%r13, %r11
	shlq	$3, %r11

	movq	-48(%rbp), %rsi		# current E row
	movq	56(%rbp), %rdi		# current G row
	movq	32(%rbp), %r9		# F base
	xorl	%eax, %eax		# i = 0

.Lef_outer:
	# Clear the current G row, whose incoming contents are undefined.
	xorl	%edx, %edx
	vxorpd	%ymm0, %ymm0, %ymm0

.Lef_clear_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lef_clear_tail
	vmovupd	%ymm0, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lef_clear_vector

.Lef_clear_tail:
	cmpq	%r15, %rdx
	jge	.Lef_clear_done
	vmovsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lef_clear_tail

.Lef_clear_done:
	movq	%r9, %r8		# current F row
	xorl	%ecx, %ecx		# j = 0

.Lef_reduce:
	vbroadcastsd	(%rsi,%rcx,8), %ymm0
	xorl	%edx, %edx		# l = 0

.Lef_update_vector:
	cmpq	-56(%rbp), %rdx
	jge	.Lef_update_tail
	vmovupd	(%r8,%rdx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%rdx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lef_update_vector

.Lef_update_tail:
	cmpq	%r15, %rdx
	jge	.Lef_update_done
	vmovsd	(%r8,%rdx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%rdx,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rdx,8)
	incq	%rdx
	jmp	.Lef_update_tail

.Lef_update_done:
	incq	%rcx
	addq	%r10, %r8
	cmpq	%r13, %rcx
	jl	.Lef_reduce

	addq	%r11, %rsi		# next E row
	addq	%r10, %rdi		# next G row
	incq	%rax
	cmpq	%r12, %rax
	jl	.Lef_outer

	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
