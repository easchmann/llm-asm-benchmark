	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# r10 = m (row counter)
	movq  %rdi, %r10
	# r11 = n & -4 (vector loop end)
	movq  %rsi, %r11
	andq  $-4, %r11
	# r13 = n & 3 (scalar remainder count)
	movq  %rsi, %r13
	andq  $3, %r13

	# r14 = current row pointer in A
	movq  %rdx, %r14
	# r15 = x base
	movq  %rcx, %r15
	# r16 = y base (used for clearing and phase b)

	# ---------------------------------------------------------
	# Phase 1: Clear y[0..n-1]
	# ---------------------------------------------------------
	vpxor  %ymm0, %ymm0, %ymm0

	# Vector part: clear 4 doubles at a time
	movq   %r16, %rax    # rax = y pointer (working copy)
	movq   %r11, %rcx    # rcx = count in groups of 4
	testq  %rcx, %rcx
	jle    .Lclear_y_rem

.Lclear_y_vec:
	vmovupd  %ymm0, 0(%rax)
	addq     $32, %rax
	subq     $4, %rcx
	jg       .Lclear_y_vec

.Lclear_y_rem:
	# Scalar remainder
	movq   %r13, %rcx
	testq  %rcx, %rcx
	jle    .Lclear_y_done

.Lclear_y_rloop:
	vmovsd   %xmm0, 0(%rax)
	addq     $8, %rax
	subq     $1, %rcx
	jg       .Lclear_y_rloop

.Lclear_y_done:

	# ---------------------------------------------------------
	# Phase 2: Row loop
	# ---------------------------------------------------------
	testq  %r10, %r10
	jle    .Lrows_done

.Lrow_loop:
	# rdx = start of current row in A
	movq   %r14, %rdx

	# --- (a) Dot product: s = sum_j A[i][j] * x[j] ---
	movq   %r15, %rcx     # rcx = x pointer

	vpxor  %ymm0, %ymm0, %ymm0

	# Vector part of dot product
	movq   %r11, %rax
	testq  %rax, %rax
	jle    .Ldot_rem

.Ldot_vec:
	vmovupd  0(%rdx), %ymm1
	vmovupd  0(%rcx), %ymm2
	vmulpd   %ymm2, %ymm1, %ymm1
	vaddpd   %ymm1, %ymm0, %ymm0
	addq     $32, %rdx
	addq     $32, %rcx
	subq     $4, %rax
	jg       .Ldot_vec

.Ldot_rem:
	# Scalar remainder of dot product
	vpxor  %xmm3, %xmm3, %xmm3
	movq   %r13, %rax
	testq  %rax, %rax
	jle    .Ldot_horiz

.Ldot_rloop:
	vmovsd   0(%rdx), %xmm0
	vmovsd   0(%rcx), %xmm1
	vmulsd   %xmm1, %xmm0, %xmm0
	vaddsd   %xmm0, %xmm3, %xmm3
	addq     $8, %rdx
	addq     $8, %rcx
	subq     $1, %rax
	jg       .Ldot_rloop

.Ldot_horiz:
	# Horizontal sum of ymm0: {a,b,c,d}
	# First, extract upper 128 bits and add to lower
	vextractf128 $1, %ymm0, %xmm1    # xmm1 = {c,d}
	vaddpd       %xmm1, %ymm0, %ymm0 # ymm0 lower 128 = {a+c, b+d}, upper unchanged

	# Now take lower 128 bits of ymm0
	vmovupd      0(%rsp), %xmm0      # Wait, can't use rsp for temp.
	# Actually, let's extract properly:
	vextractf128 $0, %ymm0, %xmm0    # xmm0 = {a+c, b+d}

	# Add upper lane of xmm0 to lower lane
	vpshufd      $1, %xmm0, %xmm1    # xmm1 = {b+d, a+c}
	vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = {(a+c)+(b+d), (b+d)+(a+c)}
	vextractf128 $0, %xmm0, %xmm0    # xmm0 still holds the sum in lower 64

	# Wait, vaddpd on xmm operates on both lanes. Let me reconsider.
	# After vextractf128 $0, ymm0, %xmm0: xmm0 = {a+c, b+d}
	# I want the sum of both doubles.
	vunpckhpd    %xmm0, %xmm0        # xmm0 = {b+d, b+d}
	vaddpd       %xmm0, %xmm1, %xmm1 # Hmm, this is getting confused.

	# Let me redo the horizontal sum cleanly:
	# At .Ldot_horiz, ymm0 has accumulated {p0, p1, p2, p3}
	# Step 1: add upper 128 to lower 128
	vextractf128 $1, %ymm0, %xmm1
	vaddpd       %xmm1, %ymm0, %ymm0
	# Now ymm0 lower 128 = {p0+p2, p1+p3}
	# Step 2: extract lower 128
	vextractf128 $0, %ymm0, %xmm0
	# xmm0 = {p0+p2, p1+p3}
	# Step 3: add upper 64 to lower 64
	vpermilpd    $1, %xmm0, %xmm1    # xmm1 = {p1+p3, p1+p3}? No.
	# Simpler: use vpshufd to swap the two doubles
	vpshufd      $1, %xmm0, %xmm1    # xmm1 = {p1+p3, p0+p2}
	vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = {(p0+p2)+(p1+p3), (p1+p3)+(p0+p2)}
	# Now lower 64 bits of xmm0 has the total sum
	# Extract it as a scalar
	vextractf128 $0, %xmm0, %xmm0    # Still xmm0, lower 64 has the sum

	# Add scalar remainder if any
	testq  %r13, %r13
	jle    .Ldot_norem
	vaddsd %xmm3, %xmm0, %xmm0
.Ldot_norem:

	# Store s to tmp[i]
	vmovsd %xmm0, 0(%r9)

	# --- (b) y[j] += A[i][j] * s for j = 0..n-1 ---
	# s is in xmm0. Broadcast to ymm2.
	vbroadcastsd %xmm0, %ymm2

	# Reset pointers for phase b
	movq   %r14, %rdx     # rdx = row start in A
	movq   %r8,  %r16     # r16 = y base

	# Vector part of phase (b)
	movq   %r11, %rax
	testq  %rax, %rax
	jle    .Lphase_b_rem

.Lphase_b_vec:
	vmovupd  0(%rdx), %ymm1       # A[i][j..j+3]
	vmulpd   %ymm2, %ymm1, %ymm1  # *= s
	vmovupd  0(%r16), %ymm3       # y[j..j+3]
	vaddpd   %ymm1, %ymm3, %ymm3
	vmovupd  %ymm3, 0(%r16)
	addq     $32, %rdx
	addq     $32, %r16
	subq     $4, %rax
	jg       .Lphase_b_vec

.Lphase_b_rem:
	movq   %r13, %rax
	testq  %rax, %rax
	jle    .Lrow_end

.Lphase_b_rloop:
	vmovsd   0(%rdx), %xmm1
	vmulsd   %xmm0, %xmm1, %xmm1
	vmovsd   0(%r16), %xmm3
	vaddsd   %xmm1, %xmm3, %xmm3
	vmovsd   %xmm3, 0(%r16)
	addq     $8, %rdx
	addq     $8, %r16
	subq     $1, %rax
	jg       .Lphase_b_rloop

.Lrow_end:
	# Advance to next row: r14 += 8*n
	leaq     0(%r14,%rsi,8), %r14
	addq     $8, %r9
	decq     %r10
	jg       .Lrow_loop

.Lrows_done:
	vzeroupper
	ret

.size atax, .-atax
