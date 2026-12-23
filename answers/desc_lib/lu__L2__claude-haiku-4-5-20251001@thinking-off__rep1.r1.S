.globl lu

/* 
 * long lu(long n, double *A, long *ipiv)
 * rdi = n
 * rsi = A (pointer to n x n matrix of doubles, row-major)
 * rdx = ipiv (pointer to n longs)
 * 
 * Returns: first k where pivot is 0, or 0 if none
 */

lu:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	/* rdi = n, rsi = A, rdx = ipiv */
	mov	%rdi, %r12	/* r12 = n */
	mov	%rsi, %r13	/* r13 = A */
	mov	%rdx, %r14	/* r14 = ipiv */
	
	xor	%r15, %r15	/* r15 = return value (first zero pivot) */
	xor	%rbx, %rbx	/* rbx = k (current step) */
	
	/* Loop over elimination steps k = 0, ..., n-1 */
.L_k_loop:
	cmp	%r12, %rbx
	jge	.L_k_loop_end
	
	/* Find pivot: max |A[i*n + k]| for i >= k */
	mov	%rbx, %r8	/* r8 = ipiv_k = k (initially) */
	
	/* Compute offset for A[k*n + k] */
	mov	%rbx, %rax
	imul	%r12, %rax
	add	%rbx, %rax
	movsd	(%r13, %rax, 8), %xmm0	/* xmm0 = A[k*n + k] */
	
	/* Take absolute value */
	mov	$0x7fffffffffffffff, %rcx
	movq	%rcx, %xmm3
	andpd	%xmm3, %xmm0	/* xmm0 = |A[k*n + k]| */
	
	/* Loop to find max pivot for i = k+1, ..., n-1 */
	mov	%rbx, %rcx
	inc	%rcx	/* rcx = i = k+1 */
.L_find_pivot_loop:
	cmp	%r12, %rcx
	jge	.L_find_pivot_end
	
	/* Compute offset: A[rcx*n + rbx] = A[i*n + k] */
	mov	%rcx, %rax
	imul	%r12, %rax
	add	%rbx, %rax
	
	movsd	(%r13, %rax, 8), %xmm1	/* xmm1 = A[i*n + k] */
	
	/* Take absolute value */
	mov	$0x7fffffffffffffff, %r9
	movq	%r9, %xmm3
	andpd	%xmm3, %xmm1	/* xmm1 = |A[i*n + k]| */
	
	/* Compare: if |A[i*n + k]| > |A[ipiv_k*n + k]|, update pivot */
	ucomisd	%xmm1, %xmm0
	jae	.L_skip_pivot_update
	
	/* Update pivot */
	movsd	%xmm1, %xmm0
	mov	%rcx, %r8
	
.L_skip_pivot_update:
	inc	%rcx
	jmp	.L_find_pivot_loop
	
.L_find_pivot_end:
	/* r8 = ipiv_k */
	mov	%r8, (%r14, %rbx, 8)	/* ipiv[k] = ipiv_k */
	
	/* Check if pivot is zero */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jne	.L_pivot_nonzero
	
	/* Pivot is zero, record return value and continue */
	cmp	$0, %r15
	jne	.L_zero_already_set
	mov	%rbx, %r15
	add	$1, %r15	/* return k+1 */
.L_zero_already_set:
	jmp	.L_next_k
	
.L_pivot_nonzero:
	/* Swap rows k and ipiv_k */
	cmp	%rbx, %r8
	je	.L_no_swap
	
	/* Swap A[k*n + j] and A[ipiv_k*n + j] for all j */
	xor	%rcx, %rcx	/* rcx = j = 0 */
.L_swap_loop:
	cmp	%r12, %rcx
	jge	.L_swap_done
	
	/* Compute offsets */
	mov	%rbx, %rax
	imul	%r12, %rax
	add	%rcx, %rax	/* rax = offset k*n + j */
	
	mov	%r8, %r9
	imul	%r12, %r9
	add	%rcx, %r9	/* r9 = offset ipiv_k*n + j */
	
	/* Swap */
	movsd	(%r13, %rax, 8), %xmm0
	movsd	(%r13, %r9, 8), %xmm1
	movsd	%xmm1, (%r13, %rax, 8)
	movsd	%xmm0, (%r13, %r9, 8)
	
	inc	%rcx
	jmp	.L_swap_loop
	
.L_swap_done:
.L_no_swap:
	
	/* Get pivot element A[k*n + k] */
	mov	%rbx, %rax
	imul	%r12, %rax
	add	%rbx, %rax
	movsd	(%r13, %rax, 8), %xmm0	/* xmm0 = A[k*n + k] */
	
	/* Divide column k (below diagonal) by pivot */
	mov	%rbx, %rcx
	inc	%rcx	/* rcx = i = k+1 */
.L_divide_loop:
	cmp	%r12, %rcx
	jge	.L_divide_done
	
	mov	%rcx, %rax
	imul	%r12, %rax
	add	%rbx, %rax	/* rax = offset i*n + k */
	
	movsd	(%r13, %rax, 8), %xmm1	/* xmm1 = A[i*n + k] */
	divsd	%xmm0, %xmm1	/* xmm1 = A[i*n + k] / A[k*n + k] */
	movsd	%xmm1, (%r13, %rax, 8)	/* A[i*n + k] = xmm1 */
	
	inc	%rcx
	jmp	.L_divide_loop
	
.L_divide_done:
	
	/* Elimination: A[i*n + j] -= A[i*n + k] * A[k*n + j] */
	mov	%rbx, %rcx
	inc	%rcx	/* rcx = i = k+1 */
.L_elim_i_loop:
	cmp	%r12, %rcx
	jge	.L_elim_done
	
	/* Get A[i*n + k] */
	mov	%rcx, %rax
	imul	%r12, %rax
	add	%rbx, %rax
	movsd	(%r13, %rax, 8), %xmm0	/* xmm0 = A[i*n + k] */
	
	/* Loop over j = k+1, ..., n-1 */
	mov	%rbx, %r9
	inc	%r9	/* r9 = j = k+1 */
.L_elim_j_loop:
	cmp	%r12, %r9
	jge	.L_elim_j_done
	
	/* Get A[k*n + j] */
	mov	%rbx, %rax
	imul	%r12, %rax
	add	%r9, %rax
	movsd	(%r13, %rax, 8), %xmm1	/* xmm1 = A[k*n + j] */
	
	/* Get A[i*n + j] */
	mov	%rcx, %rax
	imul	%r12, %rax
	add	%r9, %rax
	movsd	(%r13, %rax, 8), %xmm2	/* xmm2 = A[i*n + j] */
	
	/* Compute A[i*n + j] -= A[i*n + k] * A[k*n + j] */
	mulsd	%xmm0, %xmm1	/* xmm1 = A[i*n + k] * A[k*n + j] */
	subsd	%xmm1, %xmm2	/* xmm2 = A[i*n + j] - xmm1 */
	movsd	%xmm2, (%r13, %rax, 8)	/* A[i*n + j] = xmm2 */
	
	inc	%r9
	jmp	.L_elim_j_loop
	
.L_elim_j_done:
	inc	%rcx
	jmp	.L_elim_i_loop
	
.L_elim_done:
	
.L_next_k:
	inc	%rbx
	jmp	.L_k_loop
	
.L_k_loop_end:
	mov	%r15, %rax	/* rax = return value */
	
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
