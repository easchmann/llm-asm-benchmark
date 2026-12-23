	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Index of (i,j,k): (i*n + j)*n + k, element size 8.
# Stencil, algebraically rewritten:
#   dst = 0.25*center + 0.125*(src(i-1)+src(i+1)+src(j-1)+src(j+1)+src(k-1)+src(k+1))
# One time step = update A->B then B->A, so we run 2*tsteps passes and
# swap the src/dst pointers after every pass.  Boundary is never stored.

heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp

	lea	(%rdi,%rdi), %r10	# r10 = 2*tsteps (number of stencil passes)
	mov	%rsi, %r8
	imul	%rsi, %r8		# r8 = n*n
	lea	(,%r8,8), %rdi		# rdi = plane pitch in bytes (n*n*8)
	mov	%rdi, %r15
	neg	%r15			# r15 = -plane pitch
	lea	-1(%rsi), %r8		# r8 = n-1 (exclusive i,j bound)
	lea	(,%rsi,8), %r9		# r9  = row pitch in bytes (n*8)
	mov	%r9, %r14
	neg	%r14			# r14 = -row pitch

	mov	%rsi, %rax
	sub	$2, %rax		# L = n-2 = interior length along k
	mov	%rax, %r11
	shr	$2, %r11		# number of full 4-wide vectors per row
	mov	%r11, (%rsp)
	and	$3, %eax		# scalar remainder (0..3)
	mov	%rax, 8(%rsp)

	vbroadcastsd .LCe(%rip), %ymm10	# 0.125 in every lane
	vbroadcastsd .LCq(%rip), %ymm11	# 0.25  in every lane

	# rdx = src, rcx = dst (swapped after every pass)
.Lpass:
	mov	%rdi, %rbx		# rbx = i-plane byte offset (i = 1)
	movl	$1, %r11d		# i = 1
.Li:
	lea	(%rbx,%r9), %r12	# r12 = row byte offset for (i, j=1)
	movl	$1, %r13d		# j = 1
.Lj:
	lea	8(%rdx,%r12), %rax	# rax -> src[i][j][1]
	lea	8(%rcx,%r12), %rbp	# rbp -> dst[i][j][1]
	mov	(%rsp), %rsi		# vector trip count
	test	%rsi, %rsi
	je	.Lscalar
.Lvec:
	vmovupd	(%rax), %ymm0		# center        (k)
	vmovupd	-8(%rax), %ymm1		# k-1
	vmovupd	8(%rax), %ymm2		# k+1
	vmovupd	(%rax,%r9), %ymm3	# j+1
	vmovupd	(%rax,%r14), %ymm4	# j-1
	vmovupd	(%rax,%rdi), %ymm5	# i+1
	vmovupd	(%rax,%r15), %ymm6	# i-1
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1	# sum of 6 neighbours
	vmulpd	%ymm10, %ymm1, %ymm1	# * 0.125
	vmulpd	%ymm11, %ymm0, %ymm0	# center * 0.25
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbp)
	add	$32, %rax
	add	$32, %rbp
	dec	%rsi
	jne	.Lvec
.Lscalar:
	mov	8(%rsp), %rsi		# remainder count (0..3)
	test	%rsi, %rsi
	je	.Lnext_row
.Lscal:
	vmovsd	(%rax), %xmm0
	vmovsd	-8(%rax), %xmm1
	vaddsd	8(%rax), %xmm1, %xmm1
	vmovsd	(%rax,%r9), %xmm2
	vaddsd	(%rax,%r14), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rax,%rdi), %xmm2
	vaddsd	(%rax,%r15), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vmulsd	%xmm11, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbp)
	add	$8, %rax
	add	$8, %rbp
	dec	%rsi
	jne	.Lscal
.Lnext_row:
	add	%r9, %r12		# ++j
	inc	%r13
	cmp	%r8, %r13
	jb	.Lj
	add	%rdi, %rbx		# ++i
	inc	%r11
	cmp	%r8, %r11
	jb	.Li

	mov	%rdx, %rax		# swap src <-> dst
	mov	%rcx, %rdx
	mov	%rax, %rcx
	dec	%r10
	jne	.Lpass

	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	heat3d, .-heat3d

	.section .rodata
	.align 8
.LCe:	.double	0.125
.LCq:	.double	0.25

	.section .note.GNU-stack,"",@progbits
