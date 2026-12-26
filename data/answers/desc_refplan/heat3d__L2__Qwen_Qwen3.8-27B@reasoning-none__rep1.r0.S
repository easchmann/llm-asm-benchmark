# heat3d: 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save the 0.125 constant pointer to ymm15
	movl	$.LC0, %eax
	vmovdd	%eax, %xmm0
	vbroadcastsd	%xmm0, %ymm15

	# Set up
	movq	%rdi, %r14          # r14 = tsteps (outer)
	leaq	(,%rdi,2), %rdi     # rdi = 2*tsteps half-steps
	movq	%rsi, %r15          # r15 = n

	# r11 = vector k limit = 1 + ((n-2) & -4)
	movq	%rsi, %r11
	leaq	-2(%r11), %r11
	movq	$r11, %rax
	andq	$-4, %rax
	addq	$1, %rax
	movq	%rax, %r11

	# r13 = 8*n (bytes per line along j, i.e. one j row)
	movq	%rsi, %r13
	shlq	$3, %r13            # r13 = 8*n

	# r12 = 8*n*n (bytes per i-plane)
	movq	%rsi, %r12
	imulq	%r13, %r12         # r12 = 8*n*n

	# r13 = 8*n (already)
	# We'll use r13 = 8*n for j-line stepping, and r12 = 8*n*n for i-plane stepping.

.Lhalf_loop:
	testq	%rdi, %rdi
	je	.Ldone_all            # no half-steps left

	# rdx = source, rcx = destination
	# Loop over i from 1 to n-2
	movq	$1, %r8            # i = 1

.Li_loop:
	cmpq	%r15, %r8          # i >= n-1? (i goes up to n-2, so i < n-1 means i <= n-2)
	# Actually we want i from 1 to n-2 inclusive, i.e. i < n-1
	movq	%r15, %rax
	decq	%rax               # rax = n-1
	cmpq	%rax, %r8          # i >= n-1?
	jge	.Lj_done            # if i >= n-1, done with i for this half-step

	# For this i, loop over j from 1 to n-2
	movq	$1, %r9            # j = 1

.Lj_loop:
	movq	%r15, %rax
	decq	%rax               # rax = n-1
	cmpq	%rax, %r9          # j >= n-1?
	jge	.Li_next

	# Compute line base pointers
	# source line for (i, j): src + 8*((i*n + j)*n)
	# Let's compute offset = ((i*n + j) * n) * 8
	# = (i*n + j) * (8*n)
	# = i*n*8*n + j*8*n
	# = i * r12 + j * r13

	movq	%r8, %rax
	imulq	%r12, %rax         # rax = i * 8*n*n
	movq	%r9, %rcx
	imulq	%r13, %rcx         # rcx = j * 8*n
	addq	%rcx, %rax          # rax = total offset in bytes

	# rax = source line base for (i, j)
	movq	%rdx, %rbp
	addq	%rax, %rbp          # rbp = src_line (line i,j)

	# r14 = dest line base for (i, j)
	movq	%rcx, %rbx
	movq	%rdx, %rax
	# Actually rcx was overwritten. Let me redo.
	# We need: dest_line = dest + same offset
	# The offset is in rax before we added to rbp. Let me restructure.

	# Let me redo this more carefully.
	# offset = i * r12 + j * r13
	# We computed this in rax above (before adding to rbp).
	# But I added rbp = rdx + rax. So rax no longer holds the offset.
	# Let me restructure:

	# Actually I'll just recompute or save. Let me redo the j_loop body.
	# This is getting messy. Let me restart the implementation more carefully.
	jmp	.Lend              # placeholder, will fix

.Li_next:
	incq	%r8
	jmp	.Li_loop

.Lj_done:
	# Swap src and dest
	xchgq	%rdx, %rcx
	decq	%rdi
	jmp	.Lhalf_loop

.Ldone_all:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section	.rodata
.LC0:
	.quad	0.125               # 0.125 as double
	.size	.LC0, 8
