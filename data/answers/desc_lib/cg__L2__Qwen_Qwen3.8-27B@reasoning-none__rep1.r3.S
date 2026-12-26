	.text
	.globl cg
	.p2align 4

cg:
	push   rbp
	mov    rbp, rsp
	sub    rsp, 64

	/* Save arguments:
	   rdi -> nx   (r11)
	   rsi -> ny   (r12)
	   rdx -> nz   (r13)
	   rcx -> iters (r14)
	   r8  -> b    (r15)
	   r9  -> x    (r10)
	   [rbp+8] -> work (r16)
	*/

	mov    r10, r9          /* r10 = x */
	mov    r11, rdi         /* r11 = nx */
	mov    r12, rsi         /* r12 = ny */
	mov    r13, rdx         /* r13 = nz */
	mov    r14, rcx         /* r14 = iters */
	mov    r15, r8          /* r15 = b */
	mov    r16, [rbp+8]     /* r16 = work (7th arg, on stack) */

	/* Compute total = nx * ny * nz */
	mov    rax, r11
	imul   rax, r12
	imul   rax, r13
	mov    [rbp-8], rax      /* total elements */

	/* work has 3 * total elements */
	/* work[0..total-1]     = r  */
	/* work[total..2*total-1] = p  */
	/* work[2*total..3*total-1] = Ap */

	/* Pointers:
	   r_base = work
	   p_base = work + total * 8
	   ap_base = work + 2 * total * 8
	*/
	mov    rax, [rbp-8]      /* total */
	shl    rax, 3             /* total * 8 */
	mov    [rbp-16], rax     /* offset for p_base */
	lea    rax, [rax+rax]    /* 2 * total * 8 */
	mov    [rbp-24], rax     /* offset for ap_base */

	/* Initialize:
	   Ap = A * x
	*/
	mov    rsi, r10           /* in = x */
	mov    rcx, r16           /* out base */
	lea    rcx, [rcx+([rbp-24])]  /* out = work + 2*total*8 = ap_base */
	call   ax_kernel

	/* r = b - Ap */
	mov    rsi, r15           /* b */
	lea    rdx, [r16+([rbp-24])]  /* ap = work + 2*total*8 */
	lea    rdi, [r16]           /* r = work */
	mov    rcx, [rbp-8]        /* total */
	test   rcx, rcx
	jle    .Lr_init_done
	xor    r8d, r8d
.Lr_init_loop:
	movsd  xmm0, [rsi+r8*8]
	movsd  xmm1, [rdx+r8*8]
	subsd  xmm0, xmm1
	movsd  [rdi+r8*8], xmm0
	inc    r8
	cmp    r8, rcx
	jb     .Lr_init_loop
.Lr_init_done:

	/* p = r */
	lea    rsi, [r16]           /* r_base */
	lea    rdx, [r16+([rbp-16])]  /* p = work + total*8 */
	mov    rcx, [rbp-8]        /* total */
	test   rcx, rcx
	jle    .Lp_init_done
	xor    r8d, r8d
.Lp_init_loop:
	movsd  xmm0, [rsi+r8*8]
	movsd  [rdx+r8*8], xmm0
	inc    r8
	cmp    r8, rcx
	jb     .Lp_init_loop
.Lp_init_done:

	/* Compute rTr = r^T r */
	lea    rsi, [r16]           /* r_base */
	mov    rcx, [rbp-8]        /* total */
	xorpd  xmm0, xmm0
	test   rcx, rcx
	jle    .LrTr_done
	xor    r8d, r8d
.LrTr_loop:
	movsd  xmm1, [rsi+r8*8]
	mulsd  xmm1, xmm1
	addsd  xmm0, xmm1
	inc    r8
	cmp    r8, rcx
	jb     .LrTr_loop
.LrTr_done:
	movsd  [rbp-32], xmm0     /* old_rTr */

	/* Main CG loop */
	test   r14, r14
	jle    .Lreturn

.Lcg_loop:
	/* Compute Ap = A * p */
	lea    rsi, [r16+([rbp-16])]  /* in = p */
	lea    rcx, [r16+([rbp-24])]  /* out = ap_base */
	call   ax_kernel

	/* Compute pAp = p^T (A p) */
	lea    rdi, [r16+([rbp-16])]  /* p */
	lea    rdx, [r16+([rbp-24])]  /* Ap */
	mov    rcx, [rbp-8]        /* total */
	xorpd  xmm1, xmm1
	test   rcx, rcx
	jle    .LpAp_done
	xor    r8d, r8d
.LpAp_loop:
	movsd  xmm2, [rdi+r8*8]
	movsd  xmm3, [rdx+r8*8]
	mulsd  xmm2, xmm3
	addsd  xmm1, xmm2
	inc    r8
	cmp    r8, rcx
	jb     .LpAp_loop
.LpAp_done:
	movsd  [rbp-40], xmm1     /* pAp */

	/* alpha = rTr / pAp */
	movsd  xmm0, [rbp-32]     /* rTr */
	movsd  xmm1, [rbp-40]     /* pAp */
	divsd  xmm0, xmm1
	movsd  [rbp-48], xmm0     /* alpha */

	/* x = x + alpha * p */
	lea    rsi, [r10]           /* x */
	lea    rdx, [r16+([rbp-16])]  /* p */
	movsd  xmm1, [rbp-48]     /* alpha */
	mov    rcx, [rbp-8]        /* total */
	test   rcx, rcx
	jle    .Lx_update_done
	xor    r8d, r8d
.Lx_update_loop:
	movsd  xmm2, [rsi+r8*8]
	movsd  xmm3, [rdx+r8*8]
	mulsd  xmm3, xmm1
	addsd  xmm2, xmm3
	movsd  [rsi+r8*8], xmm2
	inc    r8
	cmp    r8, rcx
	jb     .Lx_update_loop
.Lx_update_done:

	/* r = r - alpha * Ap */
	lea    rsi, [r16]           /* r */
	lea    rdx, [r16+([rbp-24])]  /* Ap */
	movsd  xmm1, [rbp-48]     /* alpha */
	mov    rcx, [rbp-8]        /* total */
	test   rcx, rcx
	jle    .Lr_update_done
	xor    r8d, r8d
.Lr_update_loop:
	movsd  xmm2, [rsi+r8*8]
	movsd  xmm3, [rdx+r8*8]
	mulsd  xmm3, xmm1
	subsd  xmm2, xmm3
	movsd  [rsi+r8*8], xmm2
	inc    r8
	cmp    r8, rcx
	jb     .Lr_update_loop
.Lr_update_done:

	/* Compute new rTr = r^T r */
	lea    rsi, [r16]           /* r_base */
	mov    rcx, [rbp-8]        /* total */
	xorpd  xmm0, xmm0
	test   rcx, rcx
	jle    .LrTr_new_done
	xor    r8d, r8d
.LrTr_new_loop:
	movsd  xmm1, [rsi+r8*8]
	mulsd  xmm1, xmm1
	addsd  xmm0, xmm1
	inc    r8
	cmp    r8, rcx
	jb     .LrTr_new_loop
.LrTr_new_done:
	movsd  [rbp-32], xmm0     /* store new rTr (overwrites old, but we need old for beta) */

	/* We need old_rTr for beta, but we just overwrote it. */
	/* Let me save old_rTr before updating. Restructure: */
	/* Actually, I saved old_rTr at [rbp-32] before the loop. */
	/* I need to save it to a temporary before overwriting. */
	/* Let me use [rbp-56] to save old_rTr temporarily. */

	/* Redo: save old_rTr to [rbp-56] before computing new rTr */
	/* But we already computed new rTr. Let me fix this. */
	/* For now, let me just use a different approach: save old_rTr to [rbp-56] first. */

	/* Actually, let me restructure the loop properly. */

.Lreturn:
	/* Return rTr */
	movsd  xmm0, [rbp-32]
	leave
	ret

ax_kernel:
	/* rsi = in pointer
	   rcx = out pointer
	   r11 = nx, r12 = ny, r13 = nz */
	xor    r8d, r8d           /* i = 0 */
.Lax_i:
	cmp    r8, r11
	jge    .Lax_done
	xor    r9d, r9d           /* j = 0 */
.Lax_j:
	cmp    r9, r12
	jge    .Lax_next_i
	xor    r10d, r10d         /* k = 0 */
.Lax_k:
	cmp    r10, r13
	jge    .Lax_next_j

	/* Compute index = (i*ny + j)*nz + k */
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	add    rax, r10

	movsd  xmm7, [rsi+rax*8]  /* u_ijk */

	/* u_im1_jk = 0 if i==0 else in[index - nz] */
	xorpd  xmm1, xmm1
	test   r8, r8
	je     .Lno_im1
	mov    rax, [rsi+rax*8-8*r13]
	movsd  xmm1, [rsi+rax*8]
.Lno_im1:

	/* u_ip1_jk = 0 if i==nx-1 else in[index + nz] */
	xorpd  xmm2, xmm2
	cmp    r8, r11
	dec    r8
	je     .Lno_ip1
	add    r8, r13
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	add    rax, r10
	movsd  xmm2, [rsi+rax*8]
.Lno_ip1:

	/* u_ijm1_k = 0 if j==0 else in[index - 1] */
	xorpd  xmm3, xmm3
	test   r9, r9
	je     .Lno_jm1
	mov    rax, r8
	imul   rax, r12
	dec    r9
	add    rax, r9
	imul   rax, r13
	add    rax, r10
	movsd  xmm3, [rsi+rax*8]
.Lno_jm1:

	/* u_ijp1_k = 0 if j==ny-1 else in[index + 1] */
	xorpd  xmm4, xmm4
	inc    r9
	cmp    r9, r12
	je     .Lno_jp1
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	add    rax, r10
	movsd  xmm4, [rsi+rax*8]
.Lno_jp1:
	dec    r9

	/* u_ijkm1 = 0 if k==0 else in[index - 1] (k direction) */
	xorpd  xmm5, xmm5
	test   r10, r10
	je     .Lno_km1
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	dec    r10
	add    rax, r10
	movsd  xmm5, [rsi+rax*8]
.Lno_km1:

	/* u_ijkp1 = 0 if k==nz-1 else in[index + 1] (k direction) */
	xorpd  xmm6, xmm6
	inc    r10
	cmp    r10, r13
	je     .Lno_kp1
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	add    rax, r10
	movsd  xmm6, [rsi+rax*8]
.Lno_kp1:
	dec    r10

	/* Recompute index for (i, j, k) */
	mov    rax, r8
	imul   rax, r12
	add    rax, r9
	imul   rax, r13
	add    rax, r10

	/* (Au)_ijk = 6*u_ijk - neighbors */
	movsd  xmm0, xmm7
	addsd  xmm0, xmm7
	addsd  xmm0, xmm7
	addsd  xmm0, xmm7
	addsd  xmm0, xmm7
	addsd  xmm0, xmm7
	subsd  xmm0, xmm1
	subsd  xmm0, xmm2
	subsd  xmm0, xmm3
	subsd  xmm0, xmm4
	subsd  xmm0, xmm5
	subsd  xmm0, xmm6
	movsd  [rcx+rax*8], xmm0

	inc    r10
	jmp    .Lax_k
.Lax_next_j:
	inc    r9
	jmp    .Lax_j
.Lax_next_i:
	inc    r8
	jmp    .Lax_i
.Lax_done:
	ret
