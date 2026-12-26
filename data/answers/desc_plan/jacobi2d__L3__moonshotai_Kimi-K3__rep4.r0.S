	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use after prologue:
#   rdi = time-step counter          r8  = row stride in bytes (8*n)
#   rsi = nv  = (n-2)/4              r12 = -8*n (for "up" addressing)
#   rbx = rem = (n-2)%4              rdx = A base, rcx = B base
#   r11 = A walker, r10 = B walker (both point at stencil centre)
#   r9  = row counter per sweep      rax = inner-loop counter per row
#   ymm7 = 0.2 broadcast to 4 lanes (low lane = scalar multiplier)

jacobi2d:
	push	%rbx
	push	%r12
	test	%rdi, %rdi
	jle	.Ldone

	lea	(,%rsi,8), %r8			# r8  = 8*n
	mov	%r8, %r12
	neg	%r12				# r12 = -8*n
	lea	-2(%rsi), %rax			# rax = n-2
	mov	%rax, %rsi
	shr	$2, %rsi			# rsi = nv  = (n-2)/4
	and	$3, %eax			# rax = rem = (n-2)%4
	mov	%rax, %rbx			# rbx = rem

	vbroadcastsd	.LC0(%rip), %ymm7	# ymm7 = {0.2, 0.2, 0.2, 0.2}

.Ltloop:
	# ---- sweep 1: read A (walker r11), write B (walker r10) ----
	lea	8(%rdx,%r8), %r11		# &A[1][1]
	lea	8(%rcx,%r8), %r10		# &B[1][1]
	lea	(%rbx,%rsi,4), %r9		# r9 = 4*nv + rem = n-2 rows

.Lrow1:
	mov	%rsi, %rax			# vector iterations this row
	test	%rax, %rax
	jz	.Ltail1
.Lvec1:
	vmovupd	(%r11,%r12), %ymm0		# up
	vmovupd	(%r11,%r8),  %ymm1		# down
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	-8(%r11), %ymm2			# left
	vmovupd	8(%r11),  %ymm3			# right
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r11), %ymm0, %ymm0		# centre
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	add	$32, %r11
	add	$32, %r10
	sub	$1, %rax
	jnz	.Lvec1

.Ltail1:
	mov	%rbx, %rax			# scalar remainder this row
	test	%rax, %rax
	jz	.Lrowend1
.Ltail1loop:
	vmovsd	(%r11,%r12), %xmm0		# up
	vaddsd	(%r11,%r8), %xmm0, %xmm0	# down
	vaddsd	-8(%r11), %xmm0, %xmm0		# left
	vaddsd	8(%r11),  %xmm0, %xmm0		# right
	vaddsd	(%r11),   %xmm0, %xmm0		# centre
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	add	$8, %r11
	add	$8, %r10
	sub	$1, %rax
	jnz	.Ltail1loop

.Lrowend1:
	add	$16, %r11			# skip right border of row i and
	add	$16, %r10			# left border of row i+1
	sub	$1, %r9
	jnz	.Lrow1

	# ---- sweep 2: read B (walker r10), write A (walker r11) ----
	lea	8(%rdx,%r8), %r11		# &A[1][1]
	lea	8(%rcx,%r8), %r10		# &B[1][1]
	lea	(%rbx,%rsi,4), %r9		# r9 = n-2 rows

.Lrow2:
	mov	%rsi, %rax
	test	%rax, %rax
	jz	.Ltail2
.Lvec2:
	vmovupd	(%r10,%r12), %ymm0		# up
	vmovupd	(%r10,%r8),  %ymm1		# down
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	-8(%r10), %ymm2			# left
	vmovupd	8(%r10),  %ymm3			# right
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r10), %ymm0, %ymm0		# centre
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)
	add	$32, %r11
	add	$32, %r10
	sub	$1, %rax
	jnz	.Lvec2

.Ltail2:
	mov	%rbx, %rax
	test	%rax, %rax
	jz	.Lrowend2
.Ltail2loop:
	vmovsd	(%r10,%r12), %xmm0		# up
	vaddsd	(%r10,%r8), %xmm0, %xmm0	# down
	vaddsd	-8(%r10), %xmm0, %xmm0		# left
	vaddsd	8(%r10),  %xmm0, %xmm0		# right
	vaddsd	(%r10),   %xmm0, %xmm0		# centre
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	add	$8, %r11
	add	$8, %r10
	sub	$1, %rax
	jnz	.Ltail2loop

.Lrowend2:
	add	$16, %r11
	add	$16, %r10
	sub	$1, %r9
	jnz	.Lrow2

	sub	$1, %rdi
	jnz	.Ltloop

.Ldone:
	vzeroupper
	pop	%r12
	pop	%rbx
	ret

	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.LC0:
	.double	0.2
