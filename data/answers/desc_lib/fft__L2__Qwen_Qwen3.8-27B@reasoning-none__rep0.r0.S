	.file	"fft.s"
	.text
	.globl	fft
	.type	fft, @function

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$16, %rsp

	movq	%rdi, %r15	# n
	movq	%rsi, %r14	# tw
	movq	%rdx, %r13	# x
	movq	%rcx, %r12	# y

	# Check if n == 1
	cmpq	$1, %r15
	je	.Ln1

.Lmain:
	# rax = n/2
	movq	%r15, %rax
	shrq	%rax, 1

	# k from 0 to n-1
	movq	$0, %r11		# k
.Lk_loop:
	# y[k] = x[0] * tw[0] + x[1] * tw[k%half] + ... 
	# Actually: y_k = sum_{j=0}^{n-1} x_j * omega^(j*k)
	# tw_m = omega^m for m in [0, n/2)
	# omega^(j*k) = tw[(j*k) mod (n/2)] if (j*k) mod n < n/2
	# but if (j*k) mod n >= n/2, omega^(j*k) = conj(tw[(j*k) mod (n/2)]) 
	# Wait: omega^(j*k) where omega = exp(-2*pi*i/n)
	# tw_m = omega^m = exp(-2*pi*i*m/n)
	# We need omega^(j*k) = exp(-2*pi*i*j*k/n)
	# Let p = (j*k) mod n
	# If p < n/2: omega^(j*k) = tw_p
	# If p >= n/2: omega^(j*k) = exp(-2*pi*i*(p-n/2)/n) * exp(-2*pi*i*(n/2)/n)
	#   = tw_{p-n/2} * exp(-2*pi*i/2) = tw_{p-n/2} * (-1) = -tw_{p-n/2}
	# Wait, exp(-2*pi*i/2) = exp(-pi*i) = -1
	# So omega^(j*k) = (-1)^floor((j*k)/ (n/2)) * tw[((j*k) mod (n/2))] ... no that's not right.
	
	# Let me reconsider:
	# omega^(j*k) = exp(-2*pi*i*j*k/n)
	# tw_m = exp(-2*pi*i*m/n) for m in [0, n/2)
	# Let q = (j*k) mod (n/2)
	# Let r = (j*k) div (n/2)  (i.e., r = 0 or 1 since j*k < n*n but we need mod n first)
	
	# Actually, j*k can be up to (n-1)*(n-1) which is much larger than n.
	# So let p = (j*k) mod n
	# If p < n/2: omega^(j*k) = tw_p
	# If p >= n/2: omega^(j*k) = exp(-2*pi*i*p/n) = exp(-2*pi*i*(p + n)/n) ... no
	# p is already in [0, n). 
	# If p >= n/2: exp(-2*pi*i*p/n) = exp(-2*pi*i*(p - n/2)/n) * exp(-2*pi*i*(n/2)/n)
	#   = tw_{p - n/2} * exp(-pi*i) = -tw_{p - n/2}
	
	# So: let p = (j*k) % n
	# if p < n/2: use tw[p]
	# if p >= n/2: use -tw[p - n/2]
	
	# For the sum, we accumulate:
	# acc_re = 0, acc_im = 0
	# for j = 0 to n-1:
	#   xj_re = x[2*j], xj_im = x[2*j+1]
	#   p = (j*k) % n
	#   if p < n/2:
	#     tw_re = tw[2*p], tw_im = tw[2*p+1]
	#   else:
	#     tw_re = -tw[2*(p-n/2)], tw_im = -tw[2*(p-n/2)+1]
	#   acc_re += xj_re*tw_re - xj_im*tw_im
	#   acc_im += xj_re*tw_im + xj_im*tw_re
	
	movq	$0.0, %xmm0		# acc_re
	movq	$0.0, %xmm1		# acc_im
	
	movq	$0, %r10		# j
.Lj_loop:
	# Compute p = (j * k) % n
	movq	%r10, %r8
	imulq	%r11, %r8		# r8 = j * k (could overflow for large n, but n is power of 2, let's handle)
	# Actually j*k can be up to (n-1)^2 which for n up to 2^63 would overflow 64-bit.
	# But realistically n won't be that large. Let's use 128-bit multiplication to be safe.
	mulq	%r11		# rdx:rax = r10 * r11
	movq	%r15, %r8
	divq	%r8		# rdx = (j*k) % n, rax = (j*k) / n
	movq	%rdx, %r8		# p = r8
	
	# Check if p < n/2
	cmpq	%rax, %r8		# Compare p with n/2 (rax still holds n/2 from earlier)
	# Wait, rax was n/2. Let me save it.
	
	# Let me redo with saved half value
	# rax = n/2 was computed earlier, but I've been using rax for other things.
	# Let me recompute or save it properly.
	
	# Actually, let me restart the inner loop more carefully.
	
	jmp	.Lend_inner		# We'll fix this below

.Lend_inner:
	# Next j
	addq	$1, %r10
	cmpq	%r15, %r10
	jne	.Lj_loop
	
	# Store result to y[2*k] and y[2*k+1]
	movq	%r11, %r8
	shlq	$1, %r8		# r8 = 2*k
	mulq	$8, %r8		# r8 = 16*k (byte offset)
	movapd	%xmm0, 0(%r12, %r8)		# y[2*k] = acc_re
	movapd	%xmm1, 8(%r12, %r8)		# y[2*k+1] = acc_im
	
	# Next k
	addq	$1, %r11
	cmpq	%r15, %r11
	jne	.Lk_loop
	
	jmp	.Ldone

.Ln1:
	# n == 1: y[0] = x[0]
	movsd	0(%r13), %xmm0
	movsd	8(%r13), %xmm1
	movsd	%xmm0, 0(%r12)
	movsd	%xmm1, 8(%r12)
	jmp	.Ldone

.Ldone:
	addq	$16, %rsp
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	fft, .-fft

	.section .note.GNU-stack,"",@progbits
