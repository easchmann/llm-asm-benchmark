	.text
	.globl heat3d
	.type heat3d, @function
	.align 16

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# half-steps = 2 * tsteps
	movq	%rdi, %r15
	shlq	$1, %r15

	# line_bytes = 8*n
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r12          # r12 = 8*n (line bytes)

	# plane_bytes = 8*n*n
	imulq	%rsi, %rax
	movq	%rax, %r13          # r13 = 8*n*n (plane bytes)

	# n_minus_1 = n - 1
	decq	%rsi
	movq	%rsi, %r14          # r14 = n - 1

	# vector end: k_max_vec = 1 + ((n-2) & ~3)
	# n-2 = r14 - 1
	subq	$1, %r14            # r14 = n - 2
	movq	%r14, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r11          # r11 = 1 + ((n-2) & ~3)

	# src and dst
	movq	%rdx, %rbx          # rbx = src (A initially)
	movq	%rcx, %r14          # wait, r14 was used for n-2
	# Let me reorganize. I'll use different registers.
	# Actually r14 is n-2, I need dst. Let me use rbp for dst.
	movq	%rcx, %rbp          # rbp = dst (B initially)

	# Load 0.125
	vmovaps	.LC0(%rip), %ymm15

.Lhalf_loop:
	testq	%r15, %r15
	je	.Ldone

	movq	%rbx, %rdx          # rdx = src (redundant but clear)
	movq	%rbp, %rcx          # rcx = dst

	# i loop: i = 1 to n-2
	movq	$1, %rax
.Li_loop:
	# Check i <= n-2
	# n-2 = r14, but r14 is also used for dst... no wait
	# Let me reload n-2
	# Actually I stored n-2 in r14 but then moved rcx to rbp
	# So r14 still has n-2
	cmpq	%r14, %rax
	jg	.Li_loop_end

	# base for i-plane: i * 8*n*n = i * r13
	movq	%rax, %rdx
	imulq	%r13, %rdx         # rdx = i * plane_bytes

	# j loop: j = 1 to n-2
	movq	$1, %rdx
.Lj_loop:
	cmpq	%r14, %rdx
	jg	.Lj_loop_end

	# line offset for j: j * 8*n = rdx * r12
	movq	%rdx, %rax
	imulq	%r12, %rax         # rax = j * line_bytes

	# src line for (i, j): src + i*plane_bytes + j*line_bytes
	movq	%rdx, %r15
	imulq	%r13, %r15         # r15 = i * plane_bytes
	addq	%rax, %r15          # r15 = i*plane_bytes + j*line_bytes
	leaq	(%rbx, %r15), %r10  # r10 = &src[i][j][0] (centre line)

	# dst line for (i, j)
	movq	%rdx, %r15
	imulq	%r13, %r15
	addq	%rax, %r15
	leaq	(%rbp, %r15), %r8   # r8 = &dst[i][j][0] (centre dest line)

	# Neighbour lines:
	# i-1: r10 - r13
	# i+1: r10 + r13
	# j-1: r10 - r12
	# j+1: r10 + r12

	# k loop
	movq	$1, %rax            # k = 1
	movq	%r11, %rbx          # rbx = vector end (k_max_vec)

	# Vector part: while k < rbx
	cmpq	%rbx, %rax
	jge	.Lscalar_k_loop

.Lvector_k_loop:
	# byte offset = 8*k
	shlq	$3, %rax            # rax = 8*k

	# Load centre: [r10 + rax]
	vmovupd	(%r10, %rax), %ymm0

	# Load i+1: [r10 + r13 + rax]
	leaq	(%r10, %r13), %rcx
	vmovupd	(%rcx, %rax), %ymm1

	# Load i-1: [r10 - r13 + rax]
	leaq	(%r10, %r13, -1), %rcx   # this won't work, scale can't be -1
	# Fix: use lea with subtraction
	movq	%r10, %rcx
	subq	%r13, %rcx
	vmovupd	(%rcx, %rax), %ymm2

	# Load j+1: [r10 + r12 + rax]
	leaq	(%r10, %r12), %rcx
	vmovupd	(%rcx, %rax), %ymm3

	# Load j-1: [r10 - r12 + rax]
	movq	%r10, %rcx
	subq	%r12, %rcx
	vmovupd	(%rcx, %rax), %ymm4

	# Load k+1: [r10 + rax + 8]
	vmovupd	8(%r10, %rax), %ymm5

	# Load k-1: [r10 + rax - 8]
	vmovupd	-8(%r10, %rax), %ymm6

	# d_i = ymm1 - 2*ymm0 + ymm2
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1

	# d_j = ymm3 - 2*ymm0 + ymm4
	vsubpd	%ymm0, %ymm3, %ymm3
	vsubpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3

	# d_k = ymm5 - 2*ymm0 + ymm6
	vsubpd	%ymm0, %ymm5, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5

	# result = 0.125*d_i + 0.125*d_j + 0.125*d_k + ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	# Store to [r8 + rax]
	vmovupd	%ymm1, (%r8, %rax)

	# k += 4
	addq	$4, %rax            # rax is still in byte offset form (8*k)
	# Wait, rax was 8*k, add 4 makes it 8*k+4 which is wrong
	# I need to go back to k, add 4, then convert
	# Let me fix: before the loop, rax = 8*k. After processing, k_new = k+4, so 8*k_new = rax + 32
	addq	$28, %rax           # rax = 8*(k+4) since we added 4 to k, 8*4=32, but we already added 4... 
	# Actually: rax was 8*k. We want 8*(k+4) = rax + 32.
	# I added 4, so rax = 8*k + 4. I need rax = 8*k + 32. So add 28 more.
	# That's what I did. OK.

	cmpq	%rbx, %rax         # But rbx is in k units, rax is in byte units!
	# This is wrong. I need to compare in the same units.
	# Let me fix: keep k in a separate register.

	# This is getting too messy. Let me rewrite cleanly.
	hlt

.Lscalar_k_loop:
	hlt

.Lj_loop_end:
	addq	$1, %rdx
	jmp	.Lj_loop

.Li_loop_end:
	addq	$1, %rax
	jmp	.Li_loop

.Ldone:
	xchgq	%rbx, %rbp

	decq	%r15
	jne	.Lhalf_loop

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section .rodata
	.align 16
.LC0:
	.long	0x3F300000, 0x3F300000, 0x3F300000, 0x3F300000
