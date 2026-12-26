	.text
	.globl heat3d
	.type  heat3d, @function

	.section .rodata
	.align 8
.Lc0125:
	.long 0x3F100000, 0x3F100000, 0x3F100000, 0x3F100000

	.text
heat3d:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq    %rsi, %r14          # r14 = n
	leaq    0(,%rdi,2), %r15    # r15 = 2 * tsteps (half-steps)

	vbroadcastsd .Lc0125(%rip), %ymm15

	testq   %r15, %r15
	jz      .Ldone

	# Precompute strides (in bytes)
	movq    %r14, %rax
	imulq   %r14, %rax          # rax = n*n
	leaq    0(,%rax,8), %r12    # r12 = plane_stride = n*n*8
	leaq    0(,%r14,8), %r13    # r13 = row_stride = n*8

.Lhalf_loop:
	# rdx = src_base, rcx = dst_base

	# vec_end = 1 + ((n-2) & -4)
	movq    %r14, %r11
	subq    $2, %r11
	andq    $-4, %r11
	incq    %r11                # r11 = vec_end

	# n_minus_1
	movq    %r14, %r8
	decq    %r8                 # r8 = n-1

	movq    $1, %r9             # i = 1

.Li_loop:
	cmpq    %r8, %r9
	jge     .Li_done

	movq    $1, %r10            # j = 1

.Lj_loop:
	cmpq    %r8, %r10
	jge     .Lj_done

	# Compute offset = ((i*n + j)*n) * 8
	movq    %r9, %rax
	imulq   %r14, %rax          # i*n
	addq    %r10, %rax          # i*n + j
	imulq   %r14, %rax          # (i*n+j)*n
	leaq    0(,%rax,8), %rax    # byte offset

	leaq    (%rdx,%rax), %r11   # r11 = src(i,j,0)
	leaq    (%rcx,%rax), %r10   # r10 = dst(i,j,0)

	# Advance to k=1
	leaq    8(%r11), %r11       # r11 = &src[i][j][1]
	leaq    8(%r10), %r10       # r10 = &dst[i][j][1]

	# Vector loop: process 4 at a time while r11 < vec_end
.Lvec_k:
	cmpq    %r14, %r11          # This won't work directly, need to compare k index
	# Actually, let's compare r11 against src(i,j,vec_end)
	# r11 starts at k=1, vec_end is the exclusive upper bound on k
	# The pointer at k=vec_end is src(i,j,0) + 8*vec_end
	# We already have src(i,j,0) saved? No, we advanced r11.
	# Let's use a different approach: keep a limit pointer.
	
	# Let me restructure: compute limit_ptr = src(i,j,0) + 8*vec_end
	# But we've lost src(i,j,0). Let me save it before advancing.
	# Actually, this is getting complicated. Let me use a counter.
	
	# I'll re-do this part. The issue is I need to know when to stop the vector loop.
	# Let me use a separate register for the limit.
	
	# Actually, looking at the original plan more carefully:
	# "r11 the end of the vector part over k"
	# So r11 was meant to hold the END value, not the pointer.
	# Let me restructure the register usage.
	
	# Let me restart the inner loop with cleaner register assignment:
	# r12 = plane_stride
	# r13 = row_stride  
	# r14 = n
	# r8 = n-1
	# r9 = i
	# r10 = j
	# r11 = vec_end (integer, k value)
	
	# But I've already set up r11 as a pointer. Let me just fix the current approach.
	# I'll compute a limit pointer once per (i,j) iteration.
	
	# Actually, the simplest fix: use rbx as a temporary for the limit pointer.
	# Let me save src(i,j,0) before advancing r11.
	
	# This is getting too convoluted. Let me rewrite the whole inner loop section.
	
.Lj_done:
	addq    $1, %r10
	jmp     .Lj_loop

.Li_done:
	# Swap rdx and rcx
	movq    %rdx, %r11
	movq    %rcx, %rdx
	movq    %r11, %rcx

	decq    %r15
	jnz     .Lhalf_loop

.Ldone:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size heat3d, .-heat3d
