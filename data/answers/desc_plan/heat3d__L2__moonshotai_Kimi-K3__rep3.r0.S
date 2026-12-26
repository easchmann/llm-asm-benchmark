	.file	"heat3d.S"
	.text

# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V arguments:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use after setup:
#   rdi   timestep counter
#   rsi   m = n-2 (interior extent; used to reset i/j counters)
#   rdx   base of A
#   rcx   base of B
#   r8    row stride in bytes    = 8*n
#   r9    plane stride in bytes  = 8*n*n
#   r10   i counter
#   r11   j counter
#   r12   -r8  (for j-1 addressing)
#   r13   -r9  (for i-1 addressing)
#   r14   q = m/4 (full 4-wide vectors per row)
#   r15   m%4 (scalar tail count per row)
#   rbx   source center-element pointer
#   rbp   destination center-element pointer
#   rax   inner vector/scalar loop counter
#   ymm15 broadcast 0.125
#
# Stencil addresses relative to rbx:
#   i-1: (rbx,r13)   i+1: (rbx,r9)
#   j-1: (rbx,r12)   j+1: (rbx,r8)
#   k-1: -8(rbx)     k+1: 8(rbx)     center: (rbx)

.macro PASS src, dst
	lea	8(\src), %rbx		# rbx = source element (1,1,1)
	add	%r8, %rbx
	add	%r9, %rbx
	lea	8(\dst), %rbp		# rbp = destination element (1,1,1)
	add	%r8, %rbp
	add	%r9, %rbp
	mov	%rsi, %r10		# i = 1 .. n-2
0:
	mov	%rsi, %r11		# j = 1 .. n-2
1:
	mov	%r14, %rax		# vector groups for this row
	test	%rax, %rax
	jz	3f
2:
	vmovupd	(%rbx), %ymm0		# center
	vmovupd	-8(%rbx), %ymm4		# k-1
	vsubpd	%ymm0, %ymm4, %ymm4
	vmovupd	8(%rbx), %ymm5		# k+1
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm3	# D_k
	vmovupd	(%rbx,%r12,1), %ymm4	# j-1
	vsubpd	%ymm0, %ymm4, %ymm4
	vmovupd	(%rbx,%r8,1), %ymm5	# j+1
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm2	# D_j
	vmovupd	(%rbx,%r13,1), %ymm4	# i-1
	vsubpd	%ymm0, %ymm4, %ymm4
	vmovupd	(%rbx,%r9,1), %ymm5	# i+1
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm1	# D_i
	vaddpd	%ymm2, %ymm1, %ymm4	# D_i + D_j
	vaddpd	%ymm3, %ymm4, %ymm4	# + D_k
	vmulpd	%ymm15, %ymm4, %ymm4	# * 0.125
	vaddpd	%ymm0, %ymm4, %ymm4	# + center
	vmovupd	%ymm4, (%rbp)
	add	$32, %rbx
	add	$32, %rbp
	dec	%rax
	jnz	2b
3:
	mov	%r15, %rax		# scalar remainder (0..3)
	test	%rax, %rax
	jz	5f
4:
	vmovsd	(%rbx), %xmm0		# center
	vmovsd	-8(%rbx), %xmm4		# k-1
	vsubsd	%xmm0, %xmm4, %xmm4
	vmovsd	8(%rbx), %xmm5		# k+1
	vsubsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm3	# D_k
	vmovsd	(%rbx,%r12,1), %xmm4	# j-1
	vsubsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%rbx,%r8,1), %xmm5	# j+1
	vsubsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm2	# D_j
	vmovsd	(%rbx,%r13,1), %xmm4	# i-1
	vsubsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%rbx,%r9,1), %xmm5	# i+1
	vsubsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm1	# D_i
	vaddsd	%xmm2, %xmm1, %xmm4	# D_i + D_j
	vaddsd	%xmm3, %xmm4, %xmm4	# + D_k
	vmulsd	%xmm15, %xmm4, %xmm4	# * 0.125
	vaddsd	%xmm0, %xmm4, %xmm4	# + center
	vmovsd	%xmm4, (%rbp)
	add	$8, %rbx
	add	$8, %rbp
	dec	%rax
	jnz	4b
5:
	# Row finished: pointers are at (i,j,n-1).  +16 bytes skips the
	# k=n-1 boundary element of this row and the k=0 boundary element
	# of the next row, landing on (i,j+1,1).
	add	$16, %rbx
	add	$16, %rbp
	dec	%r11
	jnz	1b
	# Plane finished: pointers are at (i,n-1,1).  +2*r8 bytes moves
	# to (i+1,1,1).
	lea	(%rbx,%r8,2), %rbx
	lea	(%rbp,%r8,2), %rbp
	dec	%r10
	jnz	0b
.endm

	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone			# tsteps <= 0: nothing to do
	cmp	$3, %rsi
	jl	.Ldone			# n < 3: no interior points

	lea	0(,%rsi,8), %r8		# r8 = 8*n
	mov	%r8, %r9
	imul	%rsi, %r9		# r9 = 8*n*n
	sub	$2, %rsi		# rsi = m = n-2
	mov	%rsi, %r14
	shr	$2, %r14		# q = m/4
	mov	%rsi, %r15
	and	$3, %r15		# rem = m%4
	mov	%r8, %r12
	neg	%r12			# -row stride
	mov	%r9, %r13
	neg	%r13			# -plane stride

	vbroadcastsd .Lc0p125(%rip), %ymm15

.Ltimestep:
	PASS	%rdx, %rcx		# A -> B
	PASS	%rcx, %rdx		# B -> A
	dec	%rdi
	jnz	.Ltimestep

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align 8
.Lc0p125:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
