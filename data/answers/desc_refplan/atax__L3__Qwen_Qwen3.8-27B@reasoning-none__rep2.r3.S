	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# Save n for use in row advancement
	movq    %rsi, %r13        # r13 = n

	# r10 = m (row counter)
	movq    %rdi, %r10
	# r11 = n & -4 (vector loop end)
	movq    %rsi, %r11
	andq    $-4, %r11
	# r12 = n & 3 (scalar remainder count)
	movq    %rsi, %r12
	andq    $3, %r12

	# r14 = current row pointer in A
	movq    %rdx, %r14
	# r15 = x base
	movq    %rcx, %r15
	# r16 = y base
	movq    %r8,  %r16

	# ---------------------------------------------------------
	# Phase 1: Clear y[0..n-1]
	# ---------------------------------------------------------
	vpxor   %ymm0, %ymm0, %ymm0

	# Vector part: clear 4 doubles at a time
	movq    %r16, %rax        # rax = y pointer (working copy)
	movq    %r11, %rcx        # rcx = count in groups of 4
	shrq    $2, %rcx
	testq   %rcx, %rcx
	jle     .Lclear_y_rem

.Lclear_y_vec:
	vmovupd %ymm0, 0(%rax)
	addq    $32, %rax
	decq    %rcx
	jg      .Lclear_y_vec

.Lclear_y_rem:
	# Scalar remainder
	movq    %r12, %rcx
	testq   %rcx, %rcx
	jle     .Lclear_y_done

.Lclear_y_rloop:
	vmovsd  %xmm0, 0(%rax)
	addq    $8, %rax
	decq    %rcx
	jg      .Lclear_y_rloop

.Lclear_y_done:

	# ---------------------------------------------------------
	# Phase 2: Row loop
	# ---------------------------------------------------------
	testq   %r10, %r10
	jle     .Lrows_done

.Lrow_loop:
	# r14 = start of current row in A

	# --- (a) Dot product: s = sum_j A[i][j] * x[j] ---
	movq    %r14, %rdx        # rdx = A row pointer
	movq    %r15, %rcx        # rcx = x pointer

	vpxor   %ymm0, %ymm0, %ymm0

	# Vector part of dot product
	movq    %r11, %rax
	shrq    $2, %rax
	testq   %rax, %rax
	jle     .Ldot_rem

.Ldot_vec:
	vmovupd 0(%rdx), %ymm1
	vmovupd 0(%rcx), %ymm2
	vmulpd  %ymm2, %ymm1, %ymm1
	vaddpd  %ymm1, %ymm0, %ymm0
	addq    $32, %rdx
	addq    $32, %rcx
	decq    %rax
	jg      .Ldot_vec

.Ldot_rem:
	# Scalar remainder of dot product
	vpxor   %xmm3, %xmm3, %xmm3
	movq    %r12, %rax
	testq   %rax, %rax
	jle     .Ldot_horiz

.Ldot_rloop:
	vmovsd  0(%rdx), %xmm0
	vmovsd  0(%rcx), %xmm1
	vmulsd  %xmm1, %xmm0, %xmm0
	vaddsd  %xmm0, %xmm3, %xmm3
	addq    $8, %rdx
	addq    $8, %rcx
	decq    %rax
	jg      .Ldot_rloop

.Ldot_horiz:
	# Horizontal sum of ymm0: {p0, p1, p2, p3}
	vextractf128 $1, %ymm0, %xmm1     # xmm1 = {p2, p3}
	vaddpd       %xmm1, %ymm0, %ymm0  # ymm0 lower 128 = {p0+p2, p1+p3}
	vextractf128 $0, %ymm0, %xmm0     # xmm0 = {p0+p2, p1+p3}
	vunpckhpd    %xmm0, %xmm0         # xmm0 = {p1+p3, p1+p3}
	vaddpd       %xmm0, %xmm1, %xmm1  # xmm1 = {p1+p3, p0+p2+p1+p3}
	vextractf128 $0, %ymm0, %xmm0     # xmm0 = {p0+p2, p1+p3}
	vaddsd       %xmm1, %xmm0, %xmm0  # lower 64 of xmm0 = total sum

	# Add scalar remainder if any
	testq   %r12, %r12
	jle     .Ldot_norem
	vaddsd  %xmm3, %xmm0, %xmm0
.Ldot_norem:

	# Store s to tmp[i]
	vmovsd  %xmm0, 0(%r9)

	# --- (b) y[j] += A[i][j] * s for j = 0..n-1 ---
	vbroadcastsd %xmm0, %ymm2

	# Reset pointers for phase b
	movq    %r14, %rdx        # rdx = row start in A
	movq    %r16, %r16        # r16 = y base (already set)

	# Vector part of phase (b)
	movq    %r11, %rax
	shrq    $2, %rax
	testq   %rax, %rax
	jle     .Lphase_b_rem

.Lphase_b_vec:
	vmovupd 0(%rdx), %ymm1
	vmulpd  %ymm2, %ymm1, %ymm1
	vmovupd 0(%r16), %ymm3
	vaddpd  %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, 0(%r16)
	addq    $32, %rdx
	addq    $32, %r16
	decq    %rax
	jg      .Lphase_b_vec

.Lphase_b_rem:
	movq    %r12, %rax
	testq   %rax, %rax
	jle     .Lrow_end

.Lphase_b_rloop:
	vmovsd  0(%rdx), %xmm1
	vmulsd  %xmm0, %xmm1, %xmm1
	vmovsd  0(%r16), %xmm3
	vaddsd  %xmm1, %xmm3, %xmm3
	vmovsd  %xmm3, 0(%r16)
	addq    $8, %rdx
	addq    $8, %r16
	decq    %rax
	jg      .Lphase_b_rloop

.Lrow_end:
	# Advance to next row
	leaq    0(%r14,%r13,8), %r14
	addq    $8, %r9
	decq    %r10
	jg      .Lrow_loop

.Lrows_done:
	vzeroupper
	ret

.size atax, .-atax
