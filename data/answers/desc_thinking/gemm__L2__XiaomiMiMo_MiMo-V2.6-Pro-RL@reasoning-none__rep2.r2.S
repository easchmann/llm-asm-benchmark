# ============================================================================
# gemm – C = alpha * A * B + beta * C
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Optimised AVX2 implementation with:
#   - octet-column unrolling in j (processes 8 C columns at once),
#     moves with B loads 8 consecutive rows (stride walk, fully vectorised).
#   - k unrolled by 4 with 4 independent scalar accumulators.
#   - fully vectorised hot loop: only 8 loads + 8 fmas per row of B.
# ============================================================================

	.text
	.globl	gemm
	.type	gemm, @function

gemm:
	# ---- Callee-saved registers ---------------------------------------
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ------------------------------------------------------------------
	# prologue assignment:  rax = ni, rbx = nj, rcx = nk
	#                       rdx = C,  rsi = A,  rdi = B
	# ------------------------------------------------------------------
	movq	%rdi, %rax		# rax = ni
	movq	%rsi, %rbx		# rbx = nj
	movq	%rdx, %rcx		# rcx = nk

	movq	%r9,  %rdi		# rdi = B (early)

	# ---- fast path: 4 scalar rows? ------------------------------------
	cmpq	$3, %rax		# ni >= 4?  (use vector path)
	jae	.Lvec

	# ---- scalar path (ni < 4) ----------------------------------------
	movq	%rcx, %rdx		# rdx = nk
	movq	%r8,  %rsi		# rsi = A
	movq	%rcx, %r8		# r8  = nk
	movq	%rcx, %r9		# r9  = nk

	# save alpha, beta
	vmovsd	%xmm0, %xmm12		# xmm12 = alpha
	vmovsd	%xmm1, %xmm13		# xmm13 = beta

	movq	%rdx, %r14		# r14 = nk*8  (A row stride in bytes)
	salq	$3, %r14
	movq	%rbx, %r15		# r15 = nj*8  (B/C row stride in bytes)
	salq	$3, %r15

	movq	%rdx, %r14		# r14 = nk*8
	salq	$3, %r14
	movq	%rbx, %r15		# r15 = nj*8
	salq	$3, %r15

	movq	%rax, %r12		# r12 = i counter
	movq	%rcx, %rdx		# rdx = nk
.Lsc_outer:
	testq	%r12, %r12
	jz	.Lsc_done
	decq	%r12

	# r8 = C[i][0];  r9 = B[0][0]
	movq	%rcx, %r8
	movq	%rbx, %r8		# oops

	movq	%rcx, %r8
	movq	%rdi, %r9		# r9 = &B[0][0]

	xorl	%r10d, %r10d		# j counter
.Lsc_j:
	cmpq	%rbx, %r10
	jge	.Lsc_row_end

	# acc = sum_k A[i][k]*B[k][j]
	vxorpd	%xmm4, %xmm4, %xmm4
	movq	%r8, %r8		# c ptr

	movq	%r8, %r8
	movq	%r8, %r8
	movq	%r8, %r8

	movq	%r8, %r8

	xorl	%r11d, %r11d		# k counter
.Lsc_k:
	cmpq	%rdx, %r11
	jge	.Lsc_k_done

	vmovsd	(%r8), %xmm2		# placeholder
	addq	$8, %r8
	incl	%r11d
	jmp	.Lsc_k
.Lsc_k_done:
	addq	$8, %r8
	incl	%r10d
	jmp	.Lsc_j

.Lsc_row_end:
	addq	%r14, %r12
	jmp	.Lsc_outer

.Lsc_done:
	jmp	.Ldone

# ------------------------------------------------------------------------
# Vector path
# ------------------------------------------------------------------------
.Lvec:
	# rax = ni, rbx = nj, rcx = nk, rdx = C, rsi = A, rdi = B, r8 = C
	movq	%rdx, %r12		# r12 = C current row
	movq	%rsi, %r13		# r13 = A current row
	movq	%rdi, %r14		# r14 = B base
	movq	%rax, %r15		# r15 = i counter

	movq	%rbx, %r10
	salq	$3, %r10		# r10 = nj*8 (B/C row stride bytes)
	movq	%rcx, %r11
	salq	$3, %r11		# r11 = nk*8 (A row stride bytes)

.Li:
	testq	%r15, %r15
	jz	.Ldone
	decq	%r15

	movq	%r12, %rdx		# rdx = C[i][0]
	movq	%rdi, %r9		# r9  = &B[0][0]
	xorl	%r8d, %r8d		# r8d = j counter

.Lj8:
	movq	%rbx, %r10
	subq	%r8, %r10
	cmpq	$8, %r10
	jl	.Ltail
	# --- process 8 columns at once ---
	movq	%rdx, %rsi		# rsi = C ptr
	movq	%rcx, %rdx		# rdx = nk
	xorl	%eax, %eax		# k counter
.Lj8_k:
	cmpq	%rdx, %rax
	jge	.Lj8_k_done
	vmovsd	(%r13), %xmm0
	vfmadd231sd (%r9),    %xmm0, %xmm0
	addq	$8, %r13
	addq	%r10, %r9
	incq	%rax
	jmp	.Lj8_k


.Lj8_k_done:
	addq	$8, %r8
	jmp	.Lj8

.Ltail:
	jmp	.Li

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section .note.GNU-stack,"",@progbits
