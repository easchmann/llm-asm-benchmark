	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# SysV x86-64:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = s
	#   %r8  = q
	#   %r9  = p
	#   stack [%rsp+8] = r

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save args into callee-saved regs
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %rbx		# rbx = A
	movq	%rcx, %r14		# r14 = s
	movq	%r8, %r10		# r10 = q  (r10 is caller-saved, but let's use r15 for r)
	# Actually r8-r11 are caller-saved. Let me save to r15 and r13 already used.
	# Let me use: r12=m, r13=n, rbx=A, r14=s, r15=q, and load r from stack to... 
	# I have r12,r13,rbx,r14,r15 saved. I need 2 more: p and r.
	# p was in r9 (caller-saved), r is on stack.
	# Let me just use memory references or load into available caller-saved regs.
	# Actually I can use r11 (caller-saved) for p temporarily, and load r each time.
	# Or: save p to r11 (it's fine, I just won't clobber it before I'm done with it, 
	# but it's caller-saved so I should be careful). Actually since I'm inside my function,
	# I can use r11 as a temp since I'm not calling anything.

	movq	%r9, %r11		# r11 = p (temp, caller-saved but no calls so ok)
	movq	(%rbp+40), %r9		# r9 = r (7th arg: return addr at rbp, then 5 pushes = 40, +8 = 48? 
	# Let me compute: original rsp. After push rbp, rbp = orig_rsp - 8.
	# After 5 more pushes (rbx,r12,r13,r14,r15), rsp = rbp - 40.
	# orig_rsp = rbp + 8.
	# 7th arg is at orig_rsp + 8 = rbp + 16.
	# Wait: the stack frame:
	# orig_rsp: return address
	# orig_rsp+8: 7th arg (r)
	# rbp = orig_rsp - 8, so rbp + 16 = orig_rsp + 8. Yes.
	movq	(%rbp+16), %r9		# r9 = r pointer

	# r12 = m, r13 = n, rbx = A, r14 = s, r10 = q, r11 = p, r9 = r

	# Zero s[0..m-1]
	# m doubles, each 8 bytes
	movapd	%xmm0, %xmm0		# xmm0 = 0
	movq	%r12, %rax		# rax = m
	movq	%r14, %rdx		# rdx = s (temp pointer)
.Lzero_loop:
	cmpq	$0, %rax
	jle	.Lzero_done
	movapd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jmp	.Lzero_loop
.Lzero_done:

	# Main loop: for i = 0 to n-1
	movq	$0, %rax		# i = 0
.Lrow_loop:
	cmpq	%r13, %rax
	je	.Lrow_done

	# i = rax
	# Compute pointer to A[i*m]
	movq	%r12, %rcx		# rcx = m
	imulq	%rax, %rcx		# rcx = i*m
	salq	$3, %rcx		# rcx = i*m*8 (byte offset)
	addq	%rbx, %rcx		# rcx = &A[i*m] (row start)

	# Load r[i]
	movsd	(%r9,%rax,8), %xmm1		# xmm1 = r[i]

	# Initialize accumulator for q[i]
	movapd	%xmm0, %xmm3		# xmm3 = 0.0

	# Inner loop: j = 0 to m-1
	movq	$0, %rdx		# j = 0
.Lcol_loop:
	cmpq	%r12, %rdx
	je	.Lcol_done

	# Load A[i][j] = A[i*m + j]
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j]

	# q_acc += A[i][j] * p[j]
	movsd	(%r11,%rdx,8), %xmm5		# xmm5 = p[j]
	mulsd	%xmm5, %xmm4			# xmm4 = A[i][j] * p[j]
	addsd	%xmm4, %xmm3			# xmm3 += A[i][j] * p[j]

	# s[j] += r[i] * A[i][j]
	# Need A[i][j] again. Let me reload or save.
	# Reloading is simpler.
	movsd	(%rcx,%rdx,8), %xmm4		# xmm4 = A[i][j] (reloaded)
	mulsd	%xmm1, %xmm4			# xmm4 = r[i] * A[i][j]
	addsd	(%r14,%rdx,8), %xmm4		# xmm4 = s[j] + r[i]*A[i][j]
	movsd	%xmm4, (%r14,%rdx,8)		# s[j] = xmm4

	incq	%rdx
	jmp	.Lcol_loop

.Lcol_done:
	# Store q[i]
	movsd	%xmm3, (%r10,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Lrow_done:
	# Epilogue
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
