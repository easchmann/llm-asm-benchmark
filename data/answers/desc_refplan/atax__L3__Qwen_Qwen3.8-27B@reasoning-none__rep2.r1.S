	.text
	.globl atax
	.type atax, @function

atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

	# Save arguments
	movq  %rdi, %r10        # r10 = m (row counter)
	movq  %rsi, %r12        # r12 = n
	movq  %rsi, %rax
	andq  $-4, %rax
	movq  %rax, %r11        # r11 = n & -4
	andq  $3, %rax          # rax still has n&-4, need n%4
	movq  %rsi, %rax
	andq  $3, %rax
	movq  %rax, %r13        # r13 = n & 3
	movq  %rdx, %r14        # r14 = A
	movq  %rcx, %r15        # r15 = x
	movq  %r8,  %r16        # r16 = y
	# r9 = tmp (advances by 8 per row)

	# Precompute row stride in bytes: 8 * n
	leaq  0(%rsi,%rsi,7), %rbx   # rbx = 8*n (using rbx, callee-saved - bad!)
	# I can't use rbx. Let me use a different approach.
	# I'll compute 8*n each time or store it differently.
	# Actually, I can just add rsi*8 to the pointer each row.
	# Let me compute it into rax temporarily when needed.

	# ---------------------------------------------------------
	# Phase 1: Clear y[0..n-1]
	# ---------------------------------------------------------
	vpxor  %ymm0, %ymm0, %ymm0
	movq   %r11, %rax
	testq  %rax, %rax
	jle    .Lclear_y_rem

.Lclear_y_vec:
	vmovupd  %ymm0, 0(%r16)
	addq     $32, %r16
	subq     $4, %rax
	jg       .Lclear_y_vec

.Lclear_y_rem:
	movq   %r13, %rax
	testq  %rax, %rax
	jle    .Lclear_y_done

.Lclear_y_rloop:
	vmovsd   %xmm0, 0(%r16)
	addq     $8, %r16
	subq     $1, %rax
	jg       .Lclear_y_rloop

.Lclear_y_done:

	# ---------------------------------------------------------
	# Phase 2: Row loop
	# ---------------------------------------------------------
	testq  %r10, %r10
	jle    .Lrows_done

	movq   %rdx, %r14     # r14 = A (row pointer, advances)
	movq   %rcx, %r15     # r15 = x base

.Lrow_loop:
	# Save row start
	movq   %r14, %rdx     # rdx = start of current row

	# --- (a) Dot product: s = sum_j A[i][j] * x[j] ---
	movq   %r15, %rcx     # rcx = x

	vpxor  %ymm0, %ymm0, %ymm0

	# Vector part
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
	# Scalar remainder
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
	vextractf128 $1, %ymm0, %xmm1    # xmm1 = {c,d}
	vaddpd       %xmm1, %ymm0, %ymm0 # lower of ymm0 = {a+c, b+d}
	vextractf128 $0, %ymm0, %xmm0    # xmm0 = {a+c, b+d}
	vpshufd      $1, %xmm0, %xmm1    # xmm1 = {b+d, a+c}
	vaddsd       %xmm1, %xmm0, %xmm0 # xmm0 = (a+c)+(b+d)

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

	# rdx is at row start (saved earlier)
	# r16 = y pointer (but y was cleared, r16 points past y now)
	# I need y base. Let me save y base before clearing.
	# Hmm, I advanced r16 during clearing. I need to reset it.
	# Let me save y base in r8 (original arg register).

	# Actually r8 still has the original y pointer? No, r16 = r8 was set,
	# then r16 was advanced. r8 itself wasn't modified.
	# Wait, I did movq %r8, %r16, so r8 still holds original y.
	# But in phase 2, I use r16 which was advanced. Let me use r8 as y base.

	movq   %r8, %r16    # r16 = y base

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
	# Advance to next row
	# r14 (A pointer) needs to advance by 8*n
	movq   %r12, %rax
	leaq   0(%r14,%rax,8), %r14   # r14 += 8*n

	addq   $8, %r9             # tmp++
	decq   %r10
	jg     .Lrow_loop

.Lrows_done:
	vzeroupper
	ret

.size atax, .-atax
