# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).
# Uses SSE2/AVX/AVX2 only (no AVX-512). No external calls.
#
# Per time step:  B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
#                                  + A[i-1][j] + A[i+1][j])
# for 1 <= i,j <= n-2, then the same from B back into A.
# Borders of both arrays are left untouched.

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	test	%rdi, %rdi
	je	.Ldone
	mov	%rdi, %rbx		# rbx = tsteps
	mov	%rsi, %r12		# r12 = n
	mov	%rdx, %r13		# r13 = A
	mov	%rcx, %r14		# r14 = B

.Lstep_loop:
	mov	%r13, %rdi		# src = A
	mov	%r14, %rsi		# dst = B
	mov	%r12, %rdx		# n
	call	.Lavg			# B[i][j] = stencil of A

	mov	%r14, %rdi		# src = B
	mov	%r13, %rdi		# (next two lines set it properly)
	mov	%r13, %rdi		# src = B (kept explicit)
	mov	%r14, %rsi		# dst = A
	mov	%r12, %rdx		# n
	call	.Lavg			# A[i][j] = stencil of B

	dec	%rbx
	jnz	.Lstep_loop

.Ldone:
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	vzeroupper
	ret
.Lsize_end:
	.size	jacobi2d, .Lsize_end - jacobi2d

# ---------------------------------------------------------------------------
# .Lavg:
#   dst[i*n + j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                         + src[(i-1)*n+j] + src[(i+1)*n+j])
#   for 1 <= i, j <= n-2. Borders untouched.
#
# Inputs:  %rdi = src, %rsi = dst, %rdx = n   (n >= 3)
# Clobbers: rax, rcx, rdi, rsi, r8-r11, ymm0, ymm1, ymm4
# ---------------------------------------------------------------------------
.Lavg:
	vmovupd	.Lc04(%rip), %ymm4	# ymm4 = {0.2, 0.2, 0.2, 0.2}
	vmovsd	.Lc04(%rip), %xmm0	# xmm0 low lane  = 0.2 (scalar tail)

	mov	%rdi, %r8		# r8  = &src[0][0]  (up row)
	lea	(%rdi,%rdx,8), %r9	# r9  = &src[1][0]  (center row)
	lea	(%r9,%rdx,8), %r10	# r10 = &src[2][0]  (down row)
	lea	(%rsi,%rdx,8), %r11	# r11 = &dst[1][0]  (dst row)

	lea	-2(%rdx), %rcx		# rcx = number of interior rows = n-2

.Lrow:
	mov	$8, %rax		# rax = byte offset of interior column 1
	lea	-2(%rdx), %rsi		# w = n-2 (recomputed EVERY row!)
	shr	$2, %rsi		# rsi = number of full 4-wide chunks
	test	%rsi, %rsi
	je	.Ltail
.Lvec:
	# vector chunk covers interior columns c .. c+3 where rax = 8*c
	vmovupd	(%r9,%rax), %ymm1			# center[c .. c+3]
	vaddpd	-8(%r9,%rax), %ymm1, %ymm1		# + center[c-1 .. c+2] (left)
	vaddpd	8(%r9,%rax), %ymm1, %ymm1		# + center[c+1 .. c+4] (right)
	vaddpd	(%r8,%rax), %ymm1, %ymm1		# + up[c .. c+3]
	vaddpd	(%r10,%rax), %ymm1, %ymm1		# + down[c .. c+3]
	vmulpd	%ymm4, %ymm1, %ymm1			# * 0.2
	vmovupd	%ymm1, (%r11,%rax)
	add	$32, %rax
	dec	%rsi
	jnz	.Lvec

.Ltail:
	lea	-2(%rdx), %rdi		# remainder columns = (n-2) & 3 (recomputed)
	and	$3, %edi
	test	%rdi, %rdi
	je	.Lnextrow
.Lscal:
	# scalar remainder covers the last interior columns
	vmovsd	(%r9,%rax), %xmm1			# center
	vaddsd	(%r8,%rax), %xmm1, %xmm1		# + up
	vaddsd	(%r10,%rax), %xmm1, %xmm1		# + down
	vaddsd	-8(%r9,%rax), %xmm1, %xmm1		# + left
	vaddsd	8(%r9,%rax), %xmm1, %xmm1		# + right
	vmulsd	%xmm0, %xmm1, %xmm1			# * 0.2
	vmovsd	%xmm1, (%r11,%rax)
	add	$8, %rax
	dec	%rdi
	jnz	.Lscal

.Lnextrow:
	mov	%r9, %r8		# up     = old center row
	lea	(%r9,%rdx,8), %r9	# center = center + n
	lea	(%r9,%rdx,8), %r10	# down   = center + n
	lea	(%r11,%rdx,8), %r11	# advance dst row
	dec	%rcx
	jnz	.Lrow
	vzeroupper
	ret

	.section	.rodata
	.align	32
.Lc04:
	.quad	0x3FC999999999999A		# 0.2
	.quad	0x3FC999999999999A		# 0.2
	.quad	0x3FC999999999999A		# 0.2
	.quad	0x3FC999999999999A		# 0.2

	.section	.note.GNU-stack,"",@progbits
