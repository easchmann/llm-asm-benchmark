	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq	%rdi, %r12		# r12 = tsteps
	shlq	$1, %r12		# r12 = 2 * tsteps (number of half-steps)
	movq	%rsi, %r14		# r14 = n

	# Compute n*n*8 (bytes per i-plane)
	movq	%r14, %rax
	imulq	%r14, %rax		# rax = n*n
	shlq	$3, %rax		# rax = n*n*8
	movq	%rax, %r13		# r13 = n*n*8

	# Compute n*8 (bytes per j-line)
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n*8
	movq	%rax, %r15		# r15 = n*8

	# Broadcast 0.125
	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm15	# ymm15 = 0.125

	movq	%rdx, %r11		# r11 = source pointer (initially A)
	movq	%rcx, %rbx		# rbx = destination pointer (initially B)

.Lhalfstep:
	cmpq	$0, %r12
	je	.Ldone

	decq	%r12

	# Loop over i from 1 to n-2
	movq	$1, %r8		# r8 = i
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2

.Liloop:
	cmpq	%r8, %rax
	jg	.Lilend
	addq	$1, %r8

	# Loop over j from 1 to n-2
	movq	$1, %r9		# r9 = j
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2

.Ljloop:
	cmpq	%r9, %rax
	jg	.Ljend
	addq	$1, %r9

	# Compute base offset for (i, j, 0): (i*n + j)*n * 8
	movq	%r8, %rax
	imulq	%r14, %rax		# rax = i*n
	addq	%r9, %rax		# rax = i*n + j
	imulq	%r14, %rax		# rax = (i*n+j)*n
	shlq	$3, %rax		# rax = byte offset

	# Source line (i, j, 0)
	movq	%r11, %r10		# r10 = source base + offset
	addq	%rax, %r10

	# Destination line (i, j, 0)
	movq	%rbx, %r9		# Save j, reuse r9 as dest line
	movq	%rbx, %r12		# r12 = dest base
	addq	%rax, %r12		# r12 = dest + offset
	# Restore j
	movq	%r14, %r9
	decq	%r9
	decq	%r9		# r9 = n-2
	# Wait, I overwrote r9. Let me use a different approach.
	# Actually, let me use rax for dest line
	movq	%rbx, %rax
	addq	%r10, %rax		# This is wrong. Let me be more careful.
	
	# Let me use rbp for dest line
	movq	%rbx, %rbp
	addq	%r10, %rbp		# rbp = dest + offset (since r10 has offset added to source)
	# Actually r10 = source_base + offset. I need dest_base + offset.
	# Let me recompute: offset is in... I lost it. Let me save offset.
	
	# Restart with cleaner approach: save offset in a register
	# offset = rax before I add to r10
	# Let me redo this section more carefully

	# Compute byte offset
	movq	%r8, %rax
	imulq	%r14, %rax		# rax = i*n
	addq	%r9, %rax		# rax = i*n + j
	imulq	%r14, %rax		# rax = (i*n+j)*n
	shlq	$3, %rax		# rax = byte offset
	movq	%rax, %r13		# Save offset in r13? No, r13 is n*n*8
	# Use a temp register. Let me use %r15 for offset temporarily
	movq	%rax, %r15		# r15 = byte offset

	# Source line (i, j, 0)
	movq	%r11, %r10
	addq	%r15, %r10		# r10 = source + offset

	# Destination line (i, j, 0)
	movq	%rbx, %rbp
	addq	%r15, %rbp		# rbp = dest + offset

	# Line i-1: r10 - n*n*8
	movq	%r10, %r12
	subq	%r13, %r12		# r12 = source line i-1

	# Line i+1: r10 + n*n*8
	movq	%r10, %rax
	addq	%r13, %rax		# rax = source line i+1
	movq	%rax, %r13		# Save in r13? No, I need r13 for n*n*8
	# Let me use different registers. This is getting messy.

	# Let me restart the whole implementation more carefully with proper register allocation.

	# I'll use:
	# r13 = n*n*8 (constant)
	# r15 = n*8 (constant)
	# r14 = n (constant)
	# r8 = i, r9 = j
	# r10 = source line (i,j,0)
	# rbp = dest line (i,j,0)
	# r12 = source line (i-1,j,0)
	# rax = source line (i+1,j,0)
	# rbx = source line (i,j-1,0)  -- wait rbx is dest pointer
	# Let me use r11 = source base, rbx = dest base (these are preserved)
	# So I can recompute line pointers each iteration

	# Line i+1: source + (i+1)*n*n*8 + j*n*8
	# Actually easier: r10 + n*n*8
	movq	%r10, %r11
	addq	%r13, %r11		# r11 = source line i+1
	# But r11 was source base. I'll use a different reg.
	# Use %rax for i+1 line
	movq	%r10, %rax
	addq	%r13, %rax		# rax = source line (i+1, j, 0)

	# Line i-1: r10 - n*n*8
	movq	%r10, %r12
	subq	%r13, %r12		# r12 = source line (i-1, j, 0)

	# Line j+1: r10 + n*8
	movq	%r10, %r11
	addq	%r15, %r11		# r11 = source line (i, j+1, 0)

	# Line j-1: r10 - n*8
	movq	%r10, %r13
	subq	%r15, %r13		# r13 = source line (i, j-1, 0)

	# Now r10 = center line, rbp = dest line
	# r12 = i-1 line, rax = i+1 line, r11 = j+1 line, r13 = j-1 line

	# Vector part: k from 1, step 4, while k+3 <= n-2
	movq	$1, %r13		# r13 = k (reusing, but r13 was j-1 line... problem)
	
	# I've run out of registers. Let me count:
	# r8=i, r9=j, r14=n, r13=n*n*8, r15=n*8, r11=src base, rbx=dest base
	# r10=center line, rbp=dest line, r12=i-1 line
	# Need: i+1, j+1, j-1 lines, and k loop counter
	# That's 5 more: rax, r11, r13, r15, and one more
	# r15 is n*8, can't use. r13 is n*n*8, can't use.
	# I need to save n*n*8 and n*8 to memory or use them differently.
	
	# Let me save them on stack or use different approach:
	# Compute line offsets relative to r10 each time using imul
	# Actually, let me just use the constants and compute each line fresh
	
	# For vector loop, k is in r13
	movq	$1, %r13		# k = 1
	movq	%r14, %rax
	decq	%rax			# rax = n-1
	decq	%rax
	decq	%rax
	decq	%rax			# rax = n-5

.Lvecloop:
	movq	%r13, %rdx
	addq	$4, %rdx
	cmpq	%rax, %rdx
	jg	.Lscalarmode

	# c = r10 + 8*k
	leaq	(%r10, %r13, 8), %r15	# r15 = &A[i][j][k]

	# d_i = A[i+1][j][k..k+3] - 2*A[i][j][k..k+3] + A[i-1][j][k..k+3]
	# A[i+1][j][k] = (r10 + n*n*8) + 8*k
	# A[i-1][j][k] = (r10 - n*n*8) + 8*k
	leaq	(%r10, %r13, 8), %rax	# rax = &A[i][j][k]
	leaq	(%rax, %r14, 0), %rax	# dummy
	# Actually: A[i+1][j][k] address = r10 + n*n*8 + 8*k
	movq	%r10, %rax
	addq	%r13, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	addq	%r14, %rax
	# This is getting ridiculous. Let me just compute addresses directly.

	# &A[i+1][j][k] = r10 + n*n*8 + 8*k
	# &A[i-1][j][k] = r10 - n*n*8 + 8*k
	# &A[i][j+1][k] = r10 + n*8 + 8*k
	# &A[i][j-1][k] = r10 - n*8 + 8*k
	# &A[i][j][k+1] = r10 + 8*(k+1) = r10 + 8*k + 8
	# &A[i][j][k-1] = r10 + 8*(k-1) = r10 + 8*k - 8

	# Load vectors
	vmovupd	(%r10, %r13, 8), %ymm2		# ymm2 = A[i][j][k..k+3] (center)

	# A[i+1][j][k..k+3]: offset = n*n*8 + 8*k from r10
	movq	%r10, %rax
	movq	%r13, %rdx
	shlq	$3, %rdx
	addq	%r14, %rdx		# This is wrong. n*n*8 is in... I overwrote it.
	
	# I've lost track of n*n*8 and n*8 because I reused registers.
	# Let me save them in memory on the stack at the top of the function.

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.long	1065353216
	.section .text
