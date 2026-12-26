.globl trmv
.text
.p2align 4,,15
trmv:
	/* Arguments (System V x86-64 calling convention):
	   rdi = n
	   rsi = L (pointer to matrix)
	   rdx = x (pointer to vector)
	   rcx = y (pointer to output vector)
	*/
	
	/* Handle edge case: n <= 0 */
	cmp $0, %rdi
	jle .done
	
	/* We'll compute y[i] = sum of L[i][j] * x[j] for j <= i */
	xor %r8, %r8        /* i = 0 */
	
.outer_loop:
	cmp %r8, %rdi       /* if i >= n, done */
	jle .done
	
	/* Compute y[i] = L[i][0]*x[0] + L[i][1]*x[1] + ... + L[i][i]*x[i] */
	vxorpd %xmm0, %xmm0, %xmm0  /* accumulator for y[i] = 0 */
	xor %r9, %r9        /* j = 0 */
	
.inner_loop:
	cmp %r9, %r8        /* if j > i, exit inner loop */
	jl .inner_loop_end
	
	/* Load L[i][j] = L[i*n + j] */
	mov %r8, %rax
	imul %rdi, %rax     /* rax = i * n */
	add %r9, %rax       /* rax = i*n + j */
	movsd (%rsi,%rax,8), %xmm1  /* xmm1 = L[i][j] */
	
	/* Load x[j] */
	movsd (%rdx,%r9,8), %xmm2   /* xmm2 = x[j] */
	
	/* Accumulate: y[i] += L[i][j] * x[j] */
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %r9             /* j++ */
	jmp .inner_loop
	
.inner_loop_end:
	/* Store y[i] = xmm0 */
	movsd %xmm0, (%rcx,%r8,8)
	
	inc %r8             /* i++ */
	jmp .outer_loop
	
.done:
	ret
