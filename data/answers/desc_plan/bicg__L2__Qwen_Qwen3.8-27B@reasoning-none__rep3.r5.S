	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Arguments (System V x86-64):
	# %rdi: m
	# %rsi: n
	# %rdx: A (const double *)
	# %rcx: s (double *)
	# %r8:  q (double *)
	# %r9:  p (const double *)
	# Stack: r (const double *)

	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9      # save p pointer

	# r is at 8*(7 pushed) + 8 = 64(%rsp) after all pushes
	movq    64(%rsp), %r15    # r pointer
	movq    %rdi, %r12        # m
	movq    %rsi, %r13        # n
	movq    %r9, %r11         # p pointer (save to callee-saved for inner loop)

	# Initialize s[0..m-1] to 0.0
	vxorpd  %xmm0, %xmm0, %xmm0
	# Use %rbx as pointer, %r14 as counter
	movq    %rcx, %rbx
	movq    %r12, %r14
	testq   %r14, %r14
	je      .Linit_done
.Linit_loop:
	movlpd  %xmm0, (%rbx)
	addq    $8, %rbx
	decq    %r14
	jnz     .Linit_loop
.Linit_done:

	# Outer loop: i = 0 to n-1
	movq    $0, %r14
	testq   %r13, %r13
	je      .Lend_outer

.Louter:
	# Compute A_row = A + i*m*8
	movq    %r14, %r10
	imulq   %r12, %r10
	leaq    (%rdx,%r10,8), %r10   # %r10 = A_row base

	# Load r[i] into %xmm0, broadcast to %ymm5
	movsd   (%r15,%r14,8), %xmm0
	vbroadcastsd %xmm0, %ymm5

	# Accumulator for q[i] dot product
	vxorpd  %ymm1, %ymm1, %ymm1

	# Inner loop over j (columns), 4 doubles at a time
	# %rbx = current offset in doubles (0 to m-1)
	# %r10 is A_row base, but we'll use %rbx as index into m
	# Let's use %r10 for A_row pointer and increment it, or use index.
	# We'll use index %rbx and compute address each time, or increment pointers.
	# Incrementing pointers is faster. Let's set up pointers.

	# We'll use:
	# %r10 = A_row base (will increment)
	# %rcx = s pointer (will increment)
	# %r11 = p pointer (will increment)
	# But %rcx and %r11 are also used as base pointers for the whole function.
	# We need to save them or use separate registers.
	# Let's use %rbx for index j, and compute addresses each iteration.
	# Or better: use pointers and restore at end of inner loop.

	# Actually, let's just use index %rbx (0-based) and compute addresses.
	movq    $0, %rbx
	movq    %r12, %r9          # save m for tail comparison? No, %r12 is m.
	# Compute number of full 4-dword iterations
	movq    %r12, %r9
	shrq    $2, %r9            # %r9 = m / 4

	testq   %r9, %r9
	je      .Ltail

.Linner_vec:
	# Load A_row[j..j+3]
	vmovupd (%r10,%rbx,8), %ymm6
	# Load p[j..j+3]
	vmovupd (%r11,%rbx,8), %ymm7
	# prod = A * p
	vmulpd  %ymm6, %ymm7, %ymm8
	# acc += prod
	vaddpd  %ymm8, %ymm1, %ymm1
	# For s: A * r[i]
	vmulpd  %ymm6, %ymm5, %ymm9
	# Load s[j..j+3]
	vmovupd (%rcx,%rbx,8), %ymm10
	# s += A * r[i]
	vaddpd  %ymm10, %ymm9, %ymm11
	# Store s
	vmovupd %ymm11, (%rcx,%rbx,8)
	# Advance
	addq    $4, %rbx
	decq    %r9
	jnz     .Linner_vec

.Ltail:
	# Handle remaining m % 4 elements
	cmpq    %r12, %rbx
	je      .Linner_done

.Ltail_loop:
	# A[j]
	movsd   (%r10,%rbx,8), %xmm6
	# p[j]
	movsd   (%r11,%rbx,8), %xmm7
	# prod = A[j] * p[j]
	mulpd   %xmm7, %xmm6
	# acc += prod (low double of ymm1)
	addpd   %xmm6, %xmm1
	# s[j] += A[j] * r[i]
	# xmm0 has r[i]
	mulpd   %xmm0, %xmm6    # xmm6 = A[j] * r[i]
	movsd   (%rcx,%rbx,8), %xmm8
	addpd   %xmm8, %xmm6
	movsd   %xmm6, (%rcx,%rbx,8)
	addq    $1, %rbx
	cmpq    %r12, %rbx
	jb      .Ltail_loop

.Linner_done:
	# Reduce ymm1 to scalar and store to q[i]
	# ymm1 has 4 partial sums in its 4 lanes.
	vextractf128 $1, %ymm1, %xmm2
	vaddpd  %xmm1, %xmm2, %xmm2
	vhaddpd %xmm2, %xmm2, %xmm2
	movlpd  %xmm2, (%r8,%r14,8)

	# Next row
	addq    $1, %r14
	cmpq    %r13, %r14
	jb      .Louter

.Lend_outer:
	vzeroupper
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size bicg, .-bicg
