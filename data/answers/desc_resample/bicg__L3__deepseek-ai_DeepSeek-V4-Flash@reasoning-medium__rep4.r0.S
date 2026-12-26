/*
 * bicg: compute s = A^T * r and q = A * p
 * A is n x m (row-major), s and p have m elements, q and r have n elements.
 * The function uses SSE2 instructions (unaligned loads/stores) for vectorization.
 */
	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	/* Prologue: save callee-saved registers */
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	/* Save parameters in callee-saved registers */
	movq %rdi, %r15          /* m */
	movq %rsi, %r14          /* n */
	movq %rdx, %r13          /* A */
	movq %rcx, %r12          /* s */
	movq %r8, %rbx           /* q */
	movq %r9, %r9            /* p (kept in r9) */

	/* -------------------- zero out s[0..m-1] -------------------- */
	xorps %xmm0, %xmm0
	movq %r12, %rdi          /* s pointer */
	movq %r15, %rax          /* m */
	movq %rax, %rcx
	shrq $1, %rcx            /* number of 128-bit chunks (2 doubles) */

.Lzero_loop:
	testq %rcx, %rcx
	jz .Lzero_rem
	movupd %xmm0, (%rdi)
	addq $16, %rdi
	decq %rcx
	jmp .Lzero_loop

.Lzero_rem:
	testb $1, %al
	jz .Lzero_done
	movsd %xmm0, (%rdi)      /* store the last element if m is odd */

.Lzero_done:

	/* -------------------- compute q = A * p -------------------- */
	xorq %rcx, %rcx          /* i = 0 */

.Lq_outer:
	cmpq %r14, %rcx
	jge .Lq_done

	/* row_ptr = A + i*m */
	movq %r15, %rax
	imulq %rcx, %rax
	leaq (%r13,%rax,8), %r8  /* row_ptr */

	/* dot product of row_ptr and p */
	movq %r15, %rdi          /* m */
	cmpq $1, %rdi
	jle .Lq_scalar_only      /* if m <= 1, scalar path */

	xorps %xmm0, %xmm0       /* accumulator (two partial sums) */
	xorq %rsi, %rsi          /* j = 0 */

.Lq_vec_loop:
	leaq 2(%rsi), %rax
	cmpq %rdi, %rax
	jg .Lq_vec_after         /* if j+2 > m, exit vector loop */

	movupd (%r8,%rsi,8), %xmm2   /* A[j], A[j+1] */
	movupd (%r9,%rsi,8), %xmm3   /* p[j], p[j+1] */
	mulpd %xmm3, %xmm2
	addpd %xmm2, %xmm0
	addq $2, %rsi
	jmp .Lq_vec_loop

.Lq_vec_after:
	cmpq %rdi, %rsi
	jge .Lq_sum              /* if j >= m, no remainder */
	/* one leftover element */
	movsd (%r8,%rsi,8), %xmm2
	movsd (%r9,%rsi,8), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0
	jmp .Lq_sum

.Lq_scalar_only:
	xorps %xmm0, %xmm0
	xorq %rsi, %rsi
.Lq_scalar_loop:
	cmpq %rdi, %rsi
	jge .Lq_sum
	movsd (%r8,%rsi,8), %xmm2
	movsd (%r9,%rsi,8), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0
	incq %rsi
	jmp .Lq_scalar_loop

.Lq_sum:
	haddpd %xmm0, %xmm0      /* sum the two partials */
	movsd %xmm0, (%rbx,%rcx,8)  /* q[i] = result */

	incq %rcx
	jmp .Lq_outer

.Lq_done:

	/* -------------------- compute s = A^T * r -------------------- */
	movq 16(%rbp), %r10      /* r pointer (on stack) */

	xorq %rcx, %rcx          /* i = 0 */

.Ls_outer:
	cmpq %r14, %rcx
	jge .Ls_done

	/* broadcast r[i] into both lanes of xmm5 */
	movsd (%r10,%rcx,8), %xmm5
	unpcklpd %xmm5, %xmm5        /* r[i] in both doubles */

	/* row_ptr = A + i*m */
	movq %r15, %rax
	imulq %rcx, %rax
	leaq (%r13,%rax,8), %r8   /* row_ptr */

	movq %r15, %rdi           /* m */
	cmpq $1, %rdi
	jle .Ls_scalar_loop       /* if m <= 1, scalar loop */

	xorq %rsi, %rsi           /* j = 0 */

.Ls_vec_loop:
	leaq 2(%rsi), %rax
	cmpq %rdi, %rax
	jg .Ls_vec_after          /* if j+2 > m, exit vector loop */

	movupd (%r8,%rsi,8), %xmm2    /* A[j], A[j+1] */
	mulpd %xmm5, %xmm2            /* multiply by r[i] */
	movupd (%r12,%rsi,8), %xmm3   /* load s[j], s[j+1] */
	addpd %xmm2, %xmm3
	movupd %xmm3, (%r12,%rsi,8)   /* store back */

	addq $2, %rsi
	jmp .Ls_vec_loop

.Ls_vec_after:
	cmpq %rdi, %rsi
	jge .Ls_next_i            /* if j >= m, no remainder */
	/* single leftover */
	movsd (%r8,%rsi,8), %xmm2
	mulsd %xmm5, %xmm2
	movsd (%r12,%rsi,8), %xmm3
	addsd %xmm2, %xmm3
	movsd %xmm3, (%r12,%rsi,8)
	jmp .Ls_next_i

.Ls_scalar_loop:
	cmpq %rdi, %rsi
	jge .Ls_next_i
	movsd (%r8,%rsi,8), %xmm2
	mulsd %xmm5, %xmm2
	movsd (%r12,%rsi,8), %xmm3
	addsd %xmm2, %xmm3
	movsd %xmm3, (%r12,%rsi,8)
	incq %rsi
	jmp .Ls_scalar_loop

.Ls_next_i:
	incq %rcx
	jmp .Ls_outer

.Ls_done:

	/* Epilogue: restore callee-saved registers and return */
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size bicg, .-bicg
