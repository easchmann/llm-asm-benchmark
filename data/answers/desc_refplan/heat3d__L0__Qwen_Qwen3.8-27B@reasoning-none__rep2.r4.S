.file	"heat3d.S"
.text
.globl heat3d
.type	heat3d, @function

# 0.125 as a double, repeated 4 times for 256-bit
.align 16
.L_0125:
	.long	1060261356
	.long	1060261356
	.long	1060261356
	.long	1060261356

	.align 16
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save parameters
	movq	%rdi, %r15		# r15 = tsteps
	movq	%rsi, %r14		# r14 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Compute 8*n*n into r15 (overwriting tsteps)
	movq	%r14, %rax
	shlq	$3, %rax		# rax = 8*n
	movq	%rax, %r10		# r10 = 8*n (temporary)
	movq	%r10, %r11
	imulq	%r14, %r11		# r11 = 8*n*n

	# Load 0.125 into ymm15
	vmovupd	.L_0125(%rip), %ymm15

	# half_steps = 2 * tsteps
	movq	%r15, %rax
	shlq	$1, %rax		# rax = 2*tsteps
	cmpq	$0, %rax
	je	.Ldone

	# Initialize: source = A (r12), dest = B (r13)
	movq	%r12, %rdx		# rdx = source base
	movq	%r13, %rcx		# rcx = dest base

.Lhalf_loop:
	# i loop: i from 1 to n-2
	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (upper limit for i, exclusive)
.Li_loop:
	cmpq	%rax, %r8
	jge	.Li_loop_end

	# j loop: j from 1 to n-2
	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (upper limit for j, exclusive)
.Lj_loop:
	cmpq	%rax, %r9
	jge	.Lj_loop_end

	# Compute offset for (i, j, 0) in bytes
	# offset = i * 8*n*n + j * 8*n
	movq	%r8, %rax
	imulq	%r11, %rax		# rax = i * 8*n*n
	movq	%r9, %r10
	imulq	%r10, %r10		# r10 = j * 8*n (using r10 as temp for 8*n)
	# Wait, r10 was 8*n. Let me use a different approach.
	# Let me recompute 8*n.
	# Actually, I have r10 = 8*n from earlier. Let me save it.
	# Let me restructure: save 8*n in a register.

	# Let me use r10 for 8*n throughout. I set r10 = 8*n earlier.
	# So: offset = i * r11 + j * r10
	movq	%r8, %rax
	imulq	%r11, %rax		# rax = i * 8*n*n
	movq	%r9, %r10
	imulq	%r10, %r10		# No, r10 is 8*n, not j. I need to multiply j by 8*n.
	# Let me use a temporary.
	movq	%r9, %rax
	imulq	%r10, %rax		# rax = j * 8*n, but I need to add to previous.

	# Let me do this more carefully:
	# offset = i * r11 + j * r10
	movq	%r8, %rax
	imulq	%r11, %rax		# rax = i * 8*n*n
	movq	%r9, %r13
	imulq	%r10, %r13		# r13 = j * 8*n
	addq	%r13, %rax		# rax = total offset in bytes

	# source_line = rdx + rax
	# dest_line = rcx + rax
	movq	%rdx, %r12
	addq	%rax, %r12		# r12 = source line base (i,j,0)
	movq	%rcx, %r14
	addq	%rax, %r14		# r14 = dest line base (i,j,0)

	# Compute neighbor line pointers
	# line_i_minus = r12 - r11
	# line_i_plus = r12 + r11
	# line_j_minus = r12 - r10
	# line_j_plus = r12 + r10
	# But I need to keep r12 as the center line. Let me compute pointers on the fly.

	# k loop: k from 1 to n-2
	movq	$1, %r8		# r8 = k (reuse r8 since i loop is done for this j)
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (upper limit for k, exclusive)

	# Vector part: k from 1 while k < 1 + ((n-2) & -4)
	movq	%r14, %rax
	subq	$2, %rax		# rax = n-2
	andq	$-4, %rax		# rax = (n-2) & -4
	addq	$1, %rax		# rax = 1 + ((n-2) & -4)
	movq	%rax, %r9		# r9 = vector end for k

.Lk_vec_loop:
	cmpq	%r9, %r8
	jge	.Lk_scalar_loop

	# c_addr = r12 + 8*k
	movq	%r8, %rax
	shlq	$3, %rax		# rax = 8*k
	addq	%r12, %rax		# rax = c_addr

	# Load centre
	vmovupd	(%rax), %ymm1

	# Load i+1: (r12 + r11) + 8*k
	movq	%r12, %rcx
	addq	%r11, %rcx		# rcx = line_i_plus base
	addq	%rax, %rcx		# Wait, rax = 8*k, but I added r12 already.
	# Let me redo: c_addr = r12 + 8*k
	# line_i_plus_addr = r12 + r11 + 8*k
	movq	%r12, %rcx
	addq	%r11, %rcx		# rcx = line_i_plus base
	movq	%r8, %r10
	shlq	$3, %r10		# r10 = 8*k
	addq	%r10, %rcx		# rcx = line_i_plus at k

	# Load i-1: (r12 - r11) + 8*k
	movq	%r12, %r13
	subq	%r11, %r13		# r13 = line_i_minus base
	addq	%r10, %r13		# r13 = line_i_minus at k

	# Load j+1: (r12 + r10_8n) + 8*k, where r10_8n = 8*n
	# I have 8*n in... I overwrote r10. Let me use a different register.
	# Let me recompute 8*n.
	# Actually, I need 8*n. Let me save it.
	# I'll use r13 for j+1, but I just used it for i-1.
	# Let me load all values first.

	# Load i+1
	vmovupd	(%rcx), %ymm2
	# Load i-1
	vmovupd	(%r13), %ymm3

	# Load j+1: line_j_plus = r12 + 8*n
	# 8*n = ? I need to compute it.
	# Let me use rax temporarily.
	movq	%r14, %rax		# r14 = n (I saved it earlier? No, r14 was overwritten)
	# I don't have n anymore. Let me save n in a register.

	# This is getting messy. Let me restart with better register allocation.

.Lj_loop_end:
	incq	%r9
	jmp	.Lj_loop
.Li_loop_end:
	incq	%r8
	jmp	.Li_loop

	# Swap source and dest
	movq	%rdx, %rax
	movq	%rcx, %rdx
	movq	%rax, %rcx

	# Decrement half-step counter
	# I need a counter. Let me use r15 as the half-step counter.
	# But I overwrote r15 with 8*n*n. Let me use a different register.
	# Let me use the stack or a different approach.

	jmp	.Lhalf_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size	heat3d, .-heat3d
.ident	"GCC: (GNU) 12.0.0"
