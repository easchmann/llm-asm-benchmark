	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# One Jacobi pass: dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                                      + src[i-1][j] + src[i+1][j])
# for 1 <= i, j <= n-2.
#   \src, \dst : base pointers (registers)
#   r15 = 8*n, r9 = n-2, ymm7 = broadcast 0.2  (set up by caller)
#   clobbers rax, r8, r10, r11, r12, r13, rbx, xmm/ymm0
.macro JPASS src, dst
	lea	(\src,%r15), %rbx	# rbx = &src[1][0]  (center row)
	mov	\src, %r12		# r12 = &src[0][0]  (row above)
	lea	(%rbx,%r15), %r13	# r13 = &src[2][0]  (row below)
	lea	(\dst,%r15), %r11	# r11 = &dst[1][0]
	mov	$1, %r8			# i = 1
1:
	cmp	%r9, %r8		# i > n-2 ?
	jg	4f
	mov	$1, %rax		# j = 1
2:					# vector loop: 4 columns at a time
	lea	3(%rax), %r10
	cmp	%r9, %r10		# j+3 > n-2 ?
	jg	3f
	vmovupd	  (%rbx,%rax,8), %ymm0	# src[i][j..j+3]
	vaddpd	 -8(%rbx,%rax,8), %ymm0, %ymm0	# left
	vaddpd	  8(%rbx,%rax,8), %ymm0, %ymm0	# right
	vaddpd	 (%r12,%rax,8), %ymm0, %ymm0	# up
	vaddpd	 (%r13,%rax,8), %ymm0, %ymm0	# down
	vmulpd	%ymm7, %ymm0, %ymm0	# * 0.2
	vmovupd	%ymm0, (%r11,%rax,8)	# dst[i][j..j+3]
	add	$4, %rax
	jmp	2b
3:					# scalar remainder loop
	cmp	%r9, %rax		# j > n-2 ?
	jg	5f
	vmovsd	  (%rbx,%rax,8), %xmm0
	vaddsd	 -8(%rbx,%rax,8), %xmm0, %xmm0
	vaddsd	  8(%rbx,%rax,8), %xmm0, %xmm0
	vaddsd	 (%r12,%rax,8), %xmm0, %xmm0
	vaddsd	 (%r13,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	add	$1, %rax
	jmp	3b
5:					# advance one row
	add	%r15, %rbx
	add	%r15, %r11
	add	%r15, %r12
	add	%r15, %r13
	add	$1, %r8
	jmp	1b
4:
.endm

# void jacobi2d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
jacobi2d:
	push	%rbx
	push	%r12
	push	%r13
	push	%r15
	lea	(,%rsi,8), %r15		# r15 = 8*n (row stride in bytes)
	lea	-2(%rsi), %r9		# r9  = n-2 (last interior index)
	vbroadcastsd .LC0(%rip), %ymm7	# ymm7 = {0.2, 0.2, 0.2, 0.2}
.Ltstep:
	JPASS	%rdx, %rcx		# B <- stencil(A)
	JPASS	%rcx, %rdx		# A <- stencil(B)
	sub	$1, %rdi
	jnz	.Ltstep
	vzeroupper
	pop	%r15
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.LC0:
	.double	0.2

	.section .note.GNU-stack,"",@progbits
