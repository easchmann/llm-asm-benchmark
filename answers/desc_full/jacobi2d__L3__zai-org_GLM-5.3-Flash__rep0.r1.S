# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).
# Uses only AVX (no AVX-512). No external calls.

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rsi, %r12		# r12 = n
	mov	%rdx, %r13		# r13 = A
	mov	%rcx, %r14		# r14 = B
	test	%rdi, %rdi
	je	.Ldone
	mov	%rdi, %rbx		# rbx = tsteps

.Lstep_loop:
	mov	%r13, %rdi		# src = A
	mov	%r14, %rsi		# dst = B
	mov	%r12, %rdx		# n
	call	.Lavg			# B[i][j] = 0.2*(A[i][j] + 4 neighbours)
	mov	%r14, %rdi		# src = B
	mov	%r13, %rsi		# dst = A
	mov	%r12, %rdx
	call	.Lavg			# A[i][j] = 0.2*(B[i][j] + neighbours)
	dec	%rbx
	jnz	.Lstep_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

.Lsize_end:
	.size	jacobi2d, .Lsize_end - jacobi2d

# ---------------------------------------------------------------------------
# .Lavg: dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                            + src[(i-1)*n+j] + src[(i+1)*n+j])
#        for 1 <= i, j <= n-2.   Borders untouched.
# Inputs: %rdi = src, %rsi = dst, %rdx = n
# Clobbers: rax, rcx, r8-r11, r15, xmm0-xmm2
# ---------------------------------------------------------------------------
.Lavg:
	vmovupd	.Lc02(%rip), %xmm0	# xmm0 = {0.2, 0.2}

	lea	(%rdi,%rdx,8), %r8	# r8 = &src[1][0]   (center row)
	mov	%rdi, %r9		# r9 = &src[0][0]   (up row)
	lea	(%r8,%rdx,8), %r10	# r10 = &src[2][0]  (down row)
	lea	(%rsi,%rdx,8), %r11	# r11 = &dst[1][0]
	lea	-2(%rdx), %rcx		# rcx = number of interior rows = n-2

.Lrow_loop:
	lea	-5(%rdx), %r15		# last starting column for a full 4-wide chunk (n-5)
	mov	$1, %rax		# rax = c, first interior column

	cmp	%r15, %rax
	jg	.Ltail
.Lvec_loop:
	# columns c .. c+3 (guaranteed c+3 <= n-2)
	vmovupd	-8(%r8,%rax,8), %xmm1		# center[c-1 .. c+2]  (left values)
	vmovupd	(%r8,%rax,8), %xmm2		# center[c .. c+3]
	vaddpd	%xmm1, %xmm2, %xmm2
	vmovupd	8(%r8,%rax,8), %xmm1		# center[c+1 .. c+4]  (right neighbours)
	vaddpd	%xmm1, %xmm2, %xmm2
	vaddpd	(%r9,%rax,8), %xmm2, %xmm2	# + up neighbours
	vaddpd	(%r10,%rax,8), %xmm2, %xmm2	# + down neighbours
	vmulpd	%xmm0, %xmm2, %xmm2		# * 0.2
	vmovupd	%xmm2, (%r11,%rax,8)
	add	$4, %rax
	cmp	%r15, %rax
	jle	.Lvec_loop

.Ltail:
	lea	-2(%rdx), %r15		# last interior column = n-2
	cmp	%r15, %rax
	jg	.Lnext_row
.Lscalar_loop:
	# column c (remainder, 1..3 elements wide)
	vmovsd	(%r8,%rax,8), %xmm2		# center
	vaddsd	(%r9,%rax,8), %xmm2, %xmm2	# + up
	vaddsd	(%r10,%rax,8), %xmm2, %xmm2	# + down
	vmovsd	-8(%r8,%rax,8), %xmm1		# left
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	8(%r8,%rax,8), %xmm1		# right
	vaddsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		# * 0.2
	vmovsd	%xmm2, (%r11,%rax,8)
	inc	%rax
	cmp	%r15, %rax
	jle	.Lscalar_loop

.Lnext_row:
	mov	%r8, %r9		# up   = old center row
	lea	(%r9,%rdx,8), %r8	# center = center + n
	lea	(%r8,%rdx,8), %r10	# down = center + n
	lea	(%r11,%rdx,8), %r11	# advance dst row
	dec	%rcx
	jnz	.Lrow_loop
	ret

	.section	.rodata
	.align	16
.Lc02:
	.quad	0x3FC999999999999A		# 0.2
	.quad	0x3FC999999999999A		# 0.2

	.section	.note.GNU-stack,"",@progbits
