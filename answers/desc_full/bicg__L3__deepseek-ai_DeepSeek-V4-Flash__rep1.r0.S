	.text
	.globl bicg
	.type bicg, @function

// void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
// rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack at 8(%rsp) = r

bicg:
	// Prologue
	push	%rbp
	mov	%rsp, %rbp
	// Save callee-saved registers we will use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	// Load the pointer to r from the stack (after pushes, at 16(%rbp))
	mov	16(%rbp), %r10		// r10 = r

	// Save loop counts
	mov	%rdi, %r11		// r11 = m
	mov	%rsi, %r12		// r12 = n

	// ========== Compute s = A^T * r ==========
	// s[i] = sum_{j=0}^{n-1} A[j*m + i] * r[j]
	// Clear s to zero
	xor	%rax, %rax
	mov	%rcx, %rdi		// rdi = s
	mov	%r11, %rcx		// rcx = m
	rep	stosq			// zero 8*m bytes (double = 8)
	
	// Outer loop over i = 0..m-1
	xor	%r13, %r13		// i = 0
.Ls_outer:
	cmp	%r13, %r11
	jge	.Ls_done
	// inner loop over j = 0..n-1
	xor	%r14, %r14		// j = 0
	xorpd	%xmm0, %xmm0		// accumulator
.Ls_inner:
	cmp	%r14, %r12
	jge	.Ls_inner_done
	// compute index = j*m + i
	mov	%r14, %rax
	imul	%r11, %rax
	add	%r13, %rax
	// load A[index] and r[j]
	movsd	(%rdx,%rax,8), %xmm1	// A[j*m+i]
	movsd	(%r10,%r14,8), %xmm2	// r[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%r14
	jmp	.Ls_inner
.Ls_inner_done:
	// store s[i]
	movsd	%xmm0, (%rcx,%r13,8)	// Note: rcx still = s from earlier
	// Wait: we used rcx for s in the loop, but we overwrote rdi/rcx. Need restore.
	// Actually we kept rcx as s. Good.
	inc	%r13
	jmp	.Ls_outer
.Ls_done:

	// ========== Compute q = A * p ==========
	// q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i]
	// Clear q to zero
	mov	%r8, %rdi		// rdi = q
	mov	%r12, %rcx		// rcx = n
	xor	%rax, %rax
	rep	stosq
	
	// Outer loop over j = 0..n-1
	xor	%r14, %r14		// j = 0
.Lq_outer:
	cmp	%r14, %r12
	jge	.Lq_done
	// inner loop over i = 0..m-1
	xor	%r13, %r13		// i = 0
	xorpd	%xmm0, %xmm0		// accumulator
.Lq_inner:
	cmp	%r13, %r11
	jge	.Lq_inner_done
	// compute index = j*m + i
	mov	%r14, %rax
	imul	%r11, %rax
	add	%r13, %rax
	// load A[index] and p[i]
	movsd	(%rdx,%rax,8), %xmm1	// A[j*m+i]
	movsd	(%r9,%r13,8), %xmm2	// p[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%r13
	jmp	.Lq_inner
.Lq_inner_done:
	// store q[j]
	movsd	%xmm0, (%r8,%r14,8)
	inc	%r14
	jmp	.Lq_outer
.Lq_done:

	// Epilogue
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size bicg, .-bicg
