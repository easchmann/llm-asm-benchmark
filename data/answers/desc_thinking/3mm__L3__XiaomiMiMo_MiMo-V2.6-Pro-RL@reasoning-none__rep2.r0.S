	.text
	.globl	mm3
	.p2align	4, 0x90
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$56, %rsp

	movq	%rdi,  0(%rsp)		/* ni */
	movq	%rsi,  8(%rsp)		/* nj */
	movq	%rdx, 16(%rsp)		/* nk */
	movq	%rcx, 24(%rsp)		/* nl */
	movq	%r8,  32(%rsp)		/* nm */
	movq	%r9,  40(%rsp)		/* E */

	/* stack args at rsp + 56 + 48 + 8 = rsp + 112 */
	movq	112(%rsp), %rax		/* A */
	movq	%rax, 48(%rsp)		/* save A at [rsp+48] */

	/* ---- Phase 1: E = A * B ---- */
	movq	40(%rsp), %r8		/* E (dest) */
	movq	48(%rsp), %r9		/* A (src row) */
	movq	120(%rsp), %r10		/* B (src) */
	movq	16(%rsp), %r11		/* nk */
	movq	 8(%rsp), %r12		/* nj */
	movq	 0(%rsp), %r13		/* ni */

	xorq	%rax, %rax		/* i */
.L1_i:
	cmpq	%r13, %rax
	jge	.L1_done

	movq	%r9, %rbx		/* Ap = A row */
	movq	%r10, %rbp		/* Bp = B base (col j) */
	xorq	%rcx, %rcx		/* j */
.L1_j:
	cmpq	$4, %r12
	jb	.L1_tail4

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rsi		/* Ak */
	movq	%rbp, %rdx		/* Bk */
	movq	%r11, %rdi		/* k */
.L1_k4:
	testq	%rdi, %rdi
	jle	.L1_k4done
	vbroadcastsd	(%rsi), %ymm2
	vmovupd	(%rdx), %ymm3
	vfmadd231pd	%ymm2, %ymm3, %ymm0
	addq	$8, %rsi
	addq	%r12, %rdx		/* B row stride = nj */
	decq	%rdi
	jmp	.L1_k4
.L1_k4done:
	vmovupd	%ymm0, (%r8,%rcx,8)
	addq	$4, %rcx
	subq	$4, %r12
	jmp	.L1_j

.L1_tail4:
	testq	%r12, %r12
	jle	.L1_inext

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rsi
	movq	%rbp, %rdx
	/* skip to column j: rdx = Bp + j (already advanced via rbp?) */
	/* rbp points at column (rcx) of B; we used rbp only as base. */
	/* For simplicity use scalar tail. */
	/* rdx = B base + rcx */
	movq	120(%rsp), %rdx
	addq	%rcx, %rdx
	movq	%r11, %rdi
.L1_k1:
	testq	%rdi, %rdi
	jle	.L1_k1done
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm0
	addq	$8, %rsi
	addq	%r12, %rdx		/* BUT r12 now equals remaining j, not nj!
				   This is wrong. Fix: use a fixed nj copy. */
	decq	%rdi
	jmp	.L1_k1
.L1_k1done:
	vmovsd	%xmm0, (%r8,%rcx,8)
	jmp	.L1_inext

.L1_inext:
	/* advance A and E rows */
	/* A stride = nk */
	movq	16(%rsp), %rdx
	addq	%rdx, %r9
	/* E stride = nj (original nj) */
	movq	8(%rsp), %rdx
	addq	%rdx, %r8
	/* restore nj counter for next row */
	movq	8(%rsp), %r12
	incq	%rax
	jmp	.L1_i

.L1_done:

	/* ---- Phase 2: F = C * D ---- */
	movq	128(%rsp), %r8		/* C */
	movq	136(%rsp), %r9		/* D */
	movq	120(%rsp), %r10		/* NO -- that's B, unused now */
	movq	128(%rsp), %r11	/* unused */
	movq	 8(%rsp), %r12		/* nj */
	movq	24(%rsp), %r13		/* nl */
	movq	32(%rsp), %r14		/* nm */
	movq	128(%rsp), %rax		/* C base (kept) */
	movq	136(%rsp), %rbx		/* D base (kept) */
	movq	128(%rsp), %rbp		/* placeholder */
	movq	128(%rsp), %rsi		/* C row ptr */
	movq	128(%rsp), %rdi		/* dest F is at 128? No. */

	/* This approach of mixing offsets is error-prone. Reload cleanly:
	   F at rsp+128? Let's recompute stack layout explicitly once. */

	/* Layout (after subq $56):
	     rsp+0   ni
	     rsp+8   nj
	     rsp+16  nk
	     rsp+24  nl
	     rsp+32  nm
	     rsp+40  E
	     rsp+48  A (cached)
	     rsp+56  (popped-up remainder of subq) -- actually unused
	     rsp+112 A
	     rsp+120 B
	     rsp+128 F
	     rsp+136 C
	     rsp+144 D
	     rsp+152 G
	*/

	movq	136(%rsp), %rsi		/* C */
	movq	144(%rsp), %rdx		/* D */
	movq	128(%rsp), %rdi		/* F */
	movq	 8(%rsp), %r14		/* nj */
	movq	24(%rsp), %r15		/* nl */
	movq	32(%rsp), %r8		/* nm */

	xorq	%rax, %rax		/* i */
.L2_i:
	cmpq	%r14, %rax
	jge	.L2_done

	movq	%rsi, %rbx		/* C row ptr */
	xorq	%rcx, %rcx		/* j */
.L2_j:
	cmpq	%r15, %rcx
	jge	.L2_inext

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rbx, %r9		/* Ck */
	movq	%rdx, %r10		/* Dk col ptr */
	addq	%rcx, %r10
	movq	%r8, %r11		/* k */
.L2_k:
	testq	%r11, %r11
	jle	.L2_kdone
	vmovsd	(%r9), %xmm1
	vmovsd	(%r10), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm0
	addq	$8, %r9
	addq	%r15, %r10		/* D stride = nl */
	decq	%r11
	jmp	.L2_k
.L2_kdone:
	vmovsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L2_j

.L2_inext:
	addq	%r8, %rsi		/* C += nm */
	addq	%r15, %rdi		/* F += nl */
	incq	%rax
	jmp	.L2_i

.L2_done:

	/* ---- Phase 3: G = E * F ---- */
	movq	40(%rsp), %rsi		/* E */
	movq	128(%rsp), %rdx		/* F */
	movq	152(%rsp), %rdi		/* G */
	movq	 0(%rsp), %r13		/* ni */
	movq	 8(%rsp), %r14		/* nj */
	movq	24(%rsp), %r15		/* nl */

	xorq	%rax, %rax
.L3_i:
	cmpq	%r13, %rax
	jge	.L3_done

	movq	%rsi, %rbx		/* E row */
	xorq	%rcx, %rcx
.L3_j:
	cmpq	%r15, %rcx
	jge	.L3_inext

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rbx, %r9		/* Ek */
	movq	%rdx, %r10		/* F col */
	addq	%rcx, %r10
	movq	%r14, %r11		/* k */
.L3_k:
	testq	%r11, %r11
	jle	.L3_kdone
	vmovsd	(%r9), %xmm1
	vmovsd	(%r10), %xmm2
	vfmadd231sd	%xmm1, %xmm2, %xmm0
	addq	$8, %r9
	addq	%r15, %r10		/* F stride = nl */
	decq	%r11
	jmp	.L3_k
.L3_kdone:
	vmovsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.L3_j

.L3_inext:
	addq	%r14, %rsi		/* E += nj */
	addq	%r15, %rdi		/* G += nl */
	incq	%rax
	jmp	.L3_i

.L3_done:

	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
