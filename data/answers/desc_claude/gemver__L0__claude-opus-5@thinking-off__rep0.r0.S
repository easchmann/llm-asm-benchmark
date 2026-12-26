	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp

	/* ---- stash everything in a local frame ----
	   -8(%rbp)  : saved rbx  (pushed)
	   stack slots (relative to %rsp after sub):
	     0(%rsp)  = alpha
	     8(%rsp)  = beta
	    16(%rsp)  = A
	    24(%rsp)  = u1
	    32(%rsp)  = v1
	    40(%rsp)  = u2
	    48(%rsp)  = v2
	*/
	vmovsd	%xmm0, 0(%rsp)		/* alpha */
	vmovsd	%xmm1, 8(%rsp)		/* beta  */
	mov	%rsi, 16(%rsp)		/* A  */
	mov	%rdx, 24(%rsp)		/* u1 */
	mov	%rcx, 32(%rsp)		/* v1 */
	mov	%r8,  40(%rsp)		/* u2 */
	mov	%r9,  48(%rsp)		/* v2 */

	mov	16(%rbp), %r12		/* w */
	mov	24(%rbp), %r13		/* x */
	mov	32(%rbp), %r14		/* y */
	mov	40(%rbp), %r15		/* z */

	mov	%rdi, %rbx		/* n */
	test	%rbx, %rbx
	jle	.Lepilogue

	mov	%rbx, %r11
	and	$-4, %r11		/* n4 = n & ~3 : vector trip count */

/* =================================================================
   Phase 1:  A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
   ================================================================= */
	mov	16(%rsp), %rsi		/* rowA = A */
	xor	%rax, %rax		/* i = 0 */
.LP1_i:
	mov	24(%rsp), %rcx
	vbroadcastsd	(%rcx,%rax,8), %ymm0	/* u1[i] */
	mov	40(%rsp), %rcx
	vbroadcastsd	(%rcx,%rax,8), %ymm1	/* u2[i] */
	mov	32(%rsp), %rcx		/* v1 */
	mov	48(%rsp), %rdx		/* v2 */

	xor	%r8, %r8		/* j = 0 */
	cmp	$0, %r11
	je	.LP1_tail
.LP1_j4:
	vmovupd	(%rcx,%r8,8), %ymm2	/* v1[j..j+3] */
	vmovupd	(%rdx,%r8,8), %ymm3	/* v2[j..j+3] */
	vmovupd	(%rsi,%r8,8), %ymm4	/* A[i][j..]  */
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%r8,8)
	add	$4, %r8
	cmp	%r11, %r8
	jb	.LP1_j4
.LP1_tail:
	cmp	%rbx, %r8
	jae	.LP1_i_next
.LP1_j1:
	vmovsd	(%rcx,%r8,8), %xmm2
	vmovsd	(%rdx,%r8,8), %xmm3
	vmovsd	(%rsi,%r8,8), %xmm4
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r8,8)
	add	$1, %r8
	cmp	%rbx, %r8
	jb	.LP1_j1
.LP1_i_next:
	lea	(%rsi,%rbx,8), %rsi	/* next row */
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.LP1_i

/* =================================================================
   Phase 2:  x[i] += beta * A[j*n+i] * y[j]
   Loop-interchanged:  for j: s = beta*y[j]; for i: x[i] += s*A[j][i]
   (A[j][i] is a contiguous row scan -> vectorizable)
   ================================================================= */
	mov	16(%rsp), %rsi		/* rowA = A */
	xor	%rax, %rax		/* j = 0 */
.LP2_j:
	vmovsd	8(%rsp), %xmm0		/* beta */
	vmulsd	(%r14,%rax,8), %xmm0, %xmm0	/* beta*y[j] */
	vbroadcastsd	%xmm0, %ymm0

	xor	%r8, %r8		/* i = 0 */
	cmp	$0, %r11
	je	.LP2_tail
.LP2_i4:
	vmovupd	(%rsi,%r8,8), %ymm1	/* A[j][i..] */
	vmovupd	(%r13,%r8,8), %ymm2	/* x[i..]    */
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r8,8)
	add	$4, %r8
	cmp	%r11, %r8
	jb	.LP2_i4
.LP2_tail:
	cmp	%rbx, %r8
	jae	.LP2_j_next
.LP2_i1:
	vmovsd	(%rsi,%r8,8), %xmm1
	vmovsd	(%r13,%r8,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r8,8)
	add	$1, %r8
	cmp	%rbx, %r8
	jb	.LP2_i1
.LP2_j_next:
	lea	(%rsi,%rbx,8), %rsi
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.LP2_j

/* =================================================================
   Phase 3:  x[i] += z[i]
   ================================================================= */
	xor	%r8, %r8
	cmp	$0, %r11
	je	.LP3_tail
.LP3_v:
	vmovupd	(%r13,%r8,8), %ymm0
	vaddpd	(%r15,%r8,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r8,8)
	add	$4, %r8
	cmp	%r11, %r8
	jb	.LP3_v
.LP3_tail:
	cmp	%rbx, %r8
	jae	.LP4
.LP3_s:
	vmovsd	(%r13,%r8,8), %xmm0
	vaddsd	(%r15,%r8,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r8,8)
	add	$1, %r8
	cmp	%rbx, %r8
	jb	.LP3_s

/* =================================================================
   Phase 4:  w[i] += alpha * A[i*n+j] * x[j]     (row dot product)
   ================================================================= */
.LP4:
	mov	16(%rsp), %rsi		/* rowA = A */
	xor	%rax, %rax		/* i = 0 */
.LP4_i:
	vxorpd	%ymm3, %ymm3, %ymm3	/* acc0 */
	vxorpd	%ymm4, %ymm4, %ymm4	/* acc1 */

	xor	%r8, %r8		/* j = 0 */
	mov	%rbx, %r9
	and	$-8, %r9		/* n8 = n & ~7 */
	test	%r9, %r9
	je	.LP4_j4chk
.LP4_j8:
	vmovupd	(%rsi,%r8,8), %ymm0
	vmovupd	32(%rsi,%r8,8), %ymm1
	vmulpd	(%r13,%r8,8), %ymm0, %ymm0
	vmulpd	32(%r13,%r8,8), %ymm1, %ymm1
	vaddpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm1, %ymm4, %ymm4
	add	$8, %r8
	cmp	%r9, %r8
	jb	.LP4_j8
.LP4_j4chk:
	vaddpd	%ymm4, %ymm3, %ymm3
	cmp	%r11, %r8
	jae	.LP4_hsum
.LP4_j4:
	vmovupd	(%rsi,%r8,8), %ymm0
	vmulpd	(%r13,%r8,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	add	$4, %r8
	cmp	%r11, %r8
	jb	.LP4_j4
.LP4_hsum:
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3	/* xmm3 = scalar sum */

	cmp	%rbx, %r8
	jae	.LP4_fin
.LP4_j1:
	vmovsd	(%rsi,%r8,8), %xmm0
	vmulsd	(%r13,%r8,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	add	$1, %r8
	cmp	%rbx, %r8
	jb	.LP4_j1
.LP4_fin:
	vmovsd	0(%rsp), %xmm0		/* alpha */
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	(%r12,%rax,8), %xmm1	/* w[i] */
	vaddsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rax,8)

	lea	(%rsi,%rbx,8), %rsi
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.LP4_i

.Lepilogue:
	vzeroupper
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
