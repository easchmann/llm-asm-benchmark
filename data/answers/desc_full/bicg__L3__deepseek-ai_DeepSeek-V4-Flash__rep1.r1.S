	.text
	.globl bicg
	.type bicg, @function

// void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
// rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack at 16(%rbp) = r after prologue

bicg:
	// Prologue
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	// Load r pointer from stack: r is at 8(%rsp) before pushes, after 5 pushes it's at 16(%rbp)
	mov	16(%rbp), %r10		// r10 = r pointer

	// Save pointers and sizes
	mov	%rdi, %r11		// r11 = m
	mov	%rsi, %r12		// r12 = n
	mov	%rdx, %rbx		// rbx = A
	mov	%rcx, %r13		// r13 = s pointer (save it!)
	mov	%r8, %r14		// r14 = q pointer (save it!)
	mov	%r9, %r15		// r15 = p pointer

	// ========== Compute s = A^T * r ==========
	// s[i] = sum_{j=0}^{n-1} A[j*m + i] * r[j]
	
	// Zero s array (m doubles)
	xor	%rax, %rax
	mov	%r13, %rdi		// rdi = s
	mov	%r11, %rcx		// rcx = m
	rep	stosq			// zero m*8 bytes

	// Outer loop over i = 0..m-1
	xor	%r8, %r8		// i = 0 (use r8 as loop counter)
.Ls_outer:
	cmp	%r8, %r11
	jge	.Ls_done
	// inner loop over j = 0..n-1
	xor	%r9, %r9		// j = 0 (use r9)
	xorpd	%xmm0, %xmm0		// accumulator
.Ls_inner:
	cmp	%r9, %r12
	jge	.Ls_inner_done
	// compute index = j*m + i
	mov	%r9, %rax
	imul	%r11, %rax
	add	%r8, %rax
	// load A[index] and r[j]
	movsd	(%rbx,%rax,8), %xmm1	// A[j*m+i]
	movsd	(%r10,%r9,8), %xmm2	// r[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%r9
	jmp	.Ls_inner
.Ls_inner_done:
	// store s[i]
	movsd	%xmm0, (%r13,%r8,8)
	inc	%r8
	jmp	.Ls_outer
.Ls_done:

	// ========== Compute q = A * p ==========
	// q[j] = sum_{i=0}^{m-1} A[j*m + i] * p[i]
	
	// Zero q array (n doubles)
	xor	%rax, %rax
	mov	%r14, %rdi		// rdi = q
	mov	%r12, %rcx		// rcx = n
	rep	stosq			// zero n*8 bytes

	// Outer loop over j = 0..n-1
	xor	%r8, %r8		// j = 0
.Lq_outer:
	cmp	%r8, %r12
	jge	.Lq_done
	// inner loop over i = 0..m-1
	xor	%r9, %r9		// i = 0
	xorpd	%xmm0, %xmm0		// accumulator
.Lq_inner:
	cmp	%r9, %r11
	jge	.Lq_inner_done
	// compute index = j*m + i
	mov	%r8, %rax
	imul	%r11, %rax
	add	%r9, %rax
	// load A[index] and p[i]
	movsd	(%rbx,%rax,8), %xmm1	// A[j*m+i]
	movsd	(%r15,%r9,8), %xmm2	// p[i]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%r9
	jmp	.Lq_inner
.Lq_inner_done:
	// store q[j]
	movsd	%xmm0, (%r14,%r8,8)
	inc	%r8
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
