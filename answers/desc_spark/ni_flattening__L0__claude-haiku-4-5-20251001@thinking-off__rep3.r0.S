.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
	# rdi = n
	# rsi = q
	# rdx = flat
	
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Guard against n < 1
	cmp	$0, %rdi
	jle	.Ldone
	
	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q
	mov	%rdx, %r14		# r14 = flat
	
	xor	%r15, %r15		# r15 = i (loop counter)
	
.Lloop:
	cmp	%r15, %r12
	jle	.Ldone
	
	# Calculate offsets for q access
	# Q(i, v) = q[7 * (i + 2) + v]
	# Q(i+1, PRES) = q[7 * (i+3) + 4]
	# Q(i-1, PRES) = q[7 * (i+1) + 4]
	# Q(i+2, PRES) = q[7 * (i+4) + 4]
	# Q(i-2, PRES) = q[7 * (i+0) + 4]
	# Q(i, GAMC) = q[7 * (i+2) + 5]
	# Q(i, PRES) = q[7 * (i+2) + 4]
	# Q(i+1, VELX) = q[7 * (i+3) + 1]
	# Q(i, VELX) = q[7 * (i+2) + 1]
	
	mov	%r15, %rax
	add	$3, %rax		# rax = i + 3
	imul	$56, %rax		# rax = 7 * (i + 3) in bytes
	movsd	40(%r13,%rax), %xmm0	# xmm0 = Q(i+1, PRES)
	
	mov	%r15, %rax
	add	$1, %rax		# rax = i + 1
	imul	$56, %rax		# rax = 7 * (i + 1) in bytes
	movsd	40(%r13,%rax), %xmm1	# xmm1 = Q(i-1, PRES)
	
	subsd	%xmm1, %xmm0		# xmm0 = Q(i+1, PRES) - Q(i-1, PRES) = dp
	
	# Take absolute value of dp
	movsd	.Lneg_mask(%rip), %xmm2
	andpd	%xmm2, %xmm0		# xmm0 = |dp|
	movsd	%xmm0, -8(%rbp)		# Save dp for later
	
	mov	%r15, %rax
	add	$4, %rax		# rax = i + 4
	imul	$56, %rax		# rax = 7 * (i + 4) in bytes
	movsd	40(%r13,%rax), %xmm3	# xmm3 = Q(i+2, PRES)
	
	mov	%r15, %rax
	imul	$56, %rax		# rax = 7 * i in bytes
	movsd	40(%r13,%rax), %xmm4	# xmm4 = Q(i-2, PRES)
	
	subsd	%xmm4, %xmm3		# xmm3 = Q(i+2, PRES) - Q(i-2, PRES) = dp2
	
	# Take absolute value of dp2
	andpd	%xmm2, %xmm3		# xmm3 = |dp2|
	
	# Calculate b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
	movsd	.Lthresh(%rip), %xmm4	# xmm4 = 1e-99
	maxsd	%xmm4, %xmm3		# xmm3 = max(dp2, 1e-99)
	
	movsd	-8(%rbp), %xmm0		# xmm0 = dp (restore)
	divsd	%xmm3, %xmm0		# xmm0 = b
	movsd	%xmm0, -16(%rbp)	# Save b
	
	# Calculate z = dp / (Q(i, GAMC) * Q(i, PRES))
	mov	%r15, %rax
	add	$2, %rax		# rax = i + 2
	imul	$56, %rax		# rax = 7 * (i + 2) in bytes
	
	movsd	40(%r13,%rax), %xmm1	# xmm1 = Q(i, PRES)
	movsd	40(%r13,%rax), %xmm5	# xmm5 = Q(i, PRES) (keep for later)
	movsd	40(%r13,%rax), %xmm2	# Reload for clarity
	mov	%rax, %rbx		# Save offset
	
	movsd	40(%r13,%rax), %xmm4	# xmm4 = Q(i, PRES)
	movsd	40(%r13,%rax), %xmm6	# xmm6 = Q(i, PRES)
	movsd	(%r13,%rbx), %xmm7	# Load from correct offset
	
	# Recalculate more carefully
	movsd	40(%r13,%rbx), %xmm1	# xmm1 = Q(i, PRES) at offset +40
	mov	%rbx, %rax
	add	$40, %rax
	cmp	%rbx, %rax
	
	# Let me recalculate indices
	# For i+2: base offset is 7*(i+2)*8 = 56*(i+2) bytes
	# PRES is element 4, so offset is 56*(i+2) + 32
	# GAMC is element 5, so offset is 56*(i+2) + 40
	
	mov	%r15, %rax
	add	$2, %rax
	imul	$56, %rax		# rax = byte offset for i+2
	
	movsd	32(%r13,%rax), %xmm1	# xmm1 = Q(i, PRES) at +32
	movsd	40(%r13,%rax), %xmm4	# xmm4 = Q(i, GAMC) at +40
	
	mulsd	%xmm4, %xmm1		# xmm1 = Q(i, GAMC) * Q(i, PRES)
	
	movsd	-8(%rbp), %xmm0		# xmm0 = dp
	divsd	%xmm1, %xmm0		# xmm0 = z
	movsd	%xmm0, -24(%rbp)	# Save z
	
	# Calculate a = (0.85 - b) / 0.10
	movsd	-16(%rbp), %xmm0	# xmm0 = b
	movsd	.L085(%rip), %xmm1	# xmm1 = 0.85
	subsd	%xmm0, %xmm1		# xmm1 = 0.85 - b
	
	movsd	.L010(%rip), %xmm2	# xmm2 = 0.10
	divsd	%xmm2, %xmm1		# xmm1 = (0.85 - b) / 0.10 = a
	
	# a = min(a, 1.0)
	movsd	.L100(%rip), %xmm2	# xmm2 = 1.0
	minsd	%xmm2, %xmm1		# xmm1 = min(a, 1.0)
	
	# a = max(a, 0.0)
	xorpd	%xmm3, %xmm3		# xmm3 = 0.0
	maxsd	%xmm3, %xmm1		# xmm1 = max(a, 0.0)
	
	movsd	%xmm1, -32(%rbp)	# Save a
	
	# Initialize f = 1.0
	movsd	.L100(%rip), %xmm0	# xmm0 = f = 1.0
	
	# Check if Q(i+1, VELX) < Q(i, VELX)
	mov	%r15, %rax
	add	$3, %rax
	imul	$56, %rax		# rax = 7 * (i + 3) in bytes
	movsd	8(%r13,%rax), %xmm1	# xmm1 = Q(i+1, VELX) at +8
	
	mov	%r15, %rax
	add	$2, %rax
	imul	$56, %rax		# rax = 7 * (i + 2) in bytes
	movsd	8(%r13,%rax), %xmm2	# xmm2 = Q(i, VELX) at +8
	
	ucomisd	%xmm2, %xmm1		# Compare Q(i+1, VELX) and Q(i, VELX)
	jnl	.Lno_compress		# If not less, skip compression
	
	# Q(i+1, VELX) < Q(i, VELX) is true
	# Calculate fz = (0.75 - z) / 0.50
	movsd	-24(%rbp), %xmm3	# xmm3 = z
	movsd	.L075(%rip), %xmm4	# xmm4 = 0.75
	subsd	%xmm3, %xmm4		# xmm4 = 0.75 - z
	
	movsd	.L050(%rip), %xmm5	# xmm5 = 0.50
	divsd	%xmm5, %xmm4		# xmm4 = (0.75 - z) / 0.50 = fz
	
	# fz = min(fz, 1.0)
	movsd	.L100(%rip), %xmm6	# xmm6 = 1.0
	minsd	%xmm6, %xmm4		# xmm4 = min(fz, 1.0)
	
	# f = max(a, fz)
	movsd	-32(%rbp), %xmm1	# xmm1 = a
	maxsd	%xmm4, %xmm1		# xmm1 = max(a, fz)
	movsd	%xmm1, %xmm0		# xmm0 = f
	
.Lno_compress:
	# flat[i] = min(f, 1.0)
	movsd	.L100(%rip), %xmm1	# xmm1 = 1.0
	minsd	%xmm1, %xmm0		# xmm0 = min(f, 1.0)
	
	# Store result
	movsd	%xmm0, (%r14,%r15,8)	# flat[i] = result
	
	inc	%r15
	jmp	.Lloop
	
.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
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
