.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
	# rdi = n
	# rsi = q
	# rdx = flat
	
	push	%rbp
	mov	%rsp, %rbp
	sub	$40, %rsp		# Allocate space for local variables
	
	# rsp is now 16-byte aligned for any calls (though we don't make any)
	# Local variables at: -8(%rbp) = dp, -16(%rbp) = dp2, -24(%rbp) = b, -32(%rbp) = z, -40(%rbp) = a
	
	# Guard against n < 1
	cmp	$0, %rdi
	jle	.Ldone
	
	xor	%r8, %r8		# r8 = i (loop counter)
	
.Lloop:
	cmp	%r8, %rdi
	jle	.Ldone
	
	# Calculate offsets for q access
	# Q(i, v) = q[7 * (i + 2) + v]
	
	# Calculate dp = Q(i+1, PRES) - Q(i-1, PRES)
	mov	%r8, %rax
	add	$3, %rax		# i + 3
	imul	$56, %rax		# 7 * (i + 3) * 8 bytes
	movsd	32(%rsi,%rax), %xmm0	# PRES is element 4: offset 4*8 = 32
	
	mov	%r8, %rax
	add	$1, %rax		# i + 1
	imul	$56, %rax
	movsd	32(%rsi,%rax), %xmm1
	
	subsd	%xmm1, %xmm0		# dp = Q(i+1, PRES) - Q(i-1, PRES)
	
	# Take absolute value of dp
	movsd	%xmm0, %xmm2
	movsd	.Lneg_mask(%rip), %xmm3
	andpd	%xmm3, %xmm2		# xmm2 = |dp|
	movsd	%xmm2, -8(%rbp)		# Save |dp|
	
	# Calculate dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	mov	%r8, %rax
	add	$4, %rax		# i + 4
	imul	$56, %rax
	movsd	32(%rsi,%rax), %xmm0
	
	mov	%r8, %rax
	add	$0, %rax		# i + 0 = i
	imul	$56, %rax
	movsd	32(%rsi,%rax), %xmm1
	
	subsd	%xmm1, %xmm0		# dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	
	# Take absolute value of dp2
	andpd	%xmm3, %xmm0		# xmm0 = |dp2|
	
	# Calculate b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
	movsd	.Lthresh(%rip), %xmm1	# 1e-99
	maxsd	%xmm1, %xmm0		# max(|dp2|, 1e-99)
	
	movsd	-8(%rbp), %xmm1		# |dp|
	divsd	%xmm0, %xmm1		# b = |dp| / max(|dp2|, 1e-99)
	movsd	%xmm1, -24(%rbp)	# Save b
	
	# Calculate z = dp / (Q(i, GAMC) * Q(i, PRES))
	mov	%r8, %rax
	add	$2, %rax		# i + 2
	imul	$56, %rax		# offset for cell i
	
	movsd	32(%rsi,%rax), %xmm0	# Q(i, PRES) at +32
	movsd	40(%rsi,%rax), %xmm1	# Q(i, GAMC) at +40
	
	mulsd	%xmm1, %xmm0		# Q(i, GAMC) * Q(i, PRES)
	
	movsd	-8(%rbp), %xmm1		# |dp|
	divsd	%xmm0, %xmm1		# z = |dp| / (Q(i, GAMC) * Q(i, PRES))
	movsd	%xmm1, -32(%rbp)	# Save z
	
	# Calculate a = (0.85 - b) / 0.10
	movsd	-24(%rbp), %xmm0	# b
	movsd	.L085(%rip), %xmm1	# 0.85
	subsd	%xmm0, %xmm1		# 0.85 - b
	
	movsd	.L010(%rip), %xmm2	# 0.10
	divsd	%xmm2, %xmm1		# (0.85 - b) / 0.10
	
	# Clamp a to [0.0, 1.0]
	xorpd	%xmm2, %xmm2		# 0.0
	movsd	.L100(%rip), %xmm3	# 1.0
	maxsd	%xmm2, %xmm1		# max(a, 0.0)
	minsd	%xmm3, %xmm1		# min(a, 1.0)
	
	movsd	%xmm1, -40(%rbp)	# Save a
	
	# Initialize f = 1.0
	movsd	.L100(%rip), %xmm4	# f = 1.0
	
	# Check if Q(i+1, VELX) < Q(i, VELX)
	mov	%r8, %rax
	add	$3, %rax		# i + 3
	imul	$56, %rax
	movsd	8(%rsi,%rax), %xmm0	# Q(i+1, VELX) at +8
	
	mov	%r8, %rax
	add	$2, %rax		# i + 2
	imul	$56, %rax
	movsd	8(%rsi,%rax), %xmm1	# Q(i, VELX) at +8
	
	ucomisd	%xmm1, %xmm0		# Compare Q(i+1, VELX) < Q(i, VELX)
	jnl	.Lno_compress		# Jump if not less
	
	# Q(i+1, VELX) < Q(i, VELX) is true
	# Calculate fz = (0.75 - z) / 0.50
	movsd	-32(%rbp), %xmm0	# z
	movsd	.L075(%rip), %xmm1	# 0.75
	subsd	%xmm0, %xmm1		# 0.75 - z
	
	movsd	.L050(%rip), %xmm2	# 0.50
	divsd	%xmm2, %xmm1		# (0.75 - z) / 0.50
	
	# Clamp fz to [0.0, 1.0]
	xorpd	%xmm2, %xmm2		# 0.0
	movsd	.L100(%rip), %xmm3	# 1.0
	maxsd	%xmm2, %xmm1		# max(fz, 0.0)
	minsd	%xmm3, %xmm1		# min(fz, 1.0)
	
	# f = max(a, fz)
	movsd	-40(%rbp), %xmm2	# a
	maxsd	%xmm1, %xmm2		# max(a, fz)
	movsd	%xmm2, %xmm4		# Update f
	
.Lno_compress:
	# flat[i] = min(f, 1.0)
	movsd	.L100(%rip), %xmm0	# 1.0
	minsd	%xmm0, %xmm4		# min(f, 1.0)
	
	# Store result: flat[i]
	movsd	%xmm4, (%rdx,%r8,8)	# flat[i] = result
	
	inc	%r8
	jmp	.Lloop
	
.Ldone:
	add	$40, %rsp
	pop	%rbp
	ret

.section .rodata
.L100:	.double 1.0
.L085:	.double 0.85
.L075:	.double 0.75
.L050:	.double 0.50
.L010:	.double 0.10
.Lthresh:	.double 1e-99
.Lneg_mask:	.quad 0x7fffffffffffffff
