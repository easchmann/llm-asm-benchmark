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

	# rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq    %rsi, %r14          # r14 = n
	leaq    0(,%rdi,2), %r15    # r15 = 2*tsteps half-steps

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

	# vec_end = 1 + ((n-2) & ~3)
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
	jae     .Li_done

	movq    $1, %r10            # j = 1

.Lj_loop:
	cmpq    %r8, %r10
	jae     .Lj_done

	# Compute offset = ((i*n + j)*n) * 8
	movq    %r9, %rax
	imulq   %r14, %rax          # i*n
	addq    %r10, %rax          # i*n + j
	imulq   %r14, %rax          # (i*n+j)*n
	leaq    0(,%rax,8), %rax    # byte offset

	leaq    (%rdx,%rax), %rbp   # rbp = src(i,j,0)
	leaq    (%rcx,%rax), %r15   # r15 = dst(i,j,0)

	# rbp = centre line start, r15 = dest line start
	# r12 = plane_stride, r13 = row_stride

	# Vector part: k from 1 while k < vec_end, step 4
	# src_ptr starts at src(i,j,1), end at src(i,j,vec_end)
	leaq    8(%rbp), %r11       # r11 = src_ptr = src(i,j,1)
	leaq    8(%r15), %r10       # r10 = dst_ptr = dst(i,j,1)

	# end_src = src(i,j,0) + 8*vec_end
	movq    %r14, %r12
	imulq   %r14, %r12
	leaq    0(,%r12,8), %r12    # r12 = plane_stride (recomputed)
	# Actually I need vec_end*8 for the end
	# Let me recompute vec_end*8
	movq    %r8, %r12           # r8 = n-1, so r12 = n-1
	# Hmm, let me just compute the end differently
	# vec_end is in the original r11 before I overwrote it... I overwrote r11 with src_ptr.
	# Let me save vec_end earlier.
	# Actually, let me restructure. I'll compute the end address directly.
	# end_k = vec_end, so end_src = src(i,j,0) + 8*vec_end
	# I still have the formula. Let me just use a different approach:
	# I'll keep vec_end in a register I haven't used yet, or recompute.
	
	# Let me recompute vec_end*8:
	movq    %r14, %r12
	subq    $2, %r12
	andq    $-4, %r12
	incq    %r12                # r12 = vec_end
	leaq    0(,%r12,8), %r12    # r12 = vec_end*8
	leaq    (%rbp,%r12), %r12   # r12 = end_src = src(i,j,0) + vec_end*8

	# Now the k-vector loop
	movq    %r12, %r12          # r12 = end_src (keep it)

.Lvec_k_loop:
	cmpq    %r12, %r11
	jae     .Lvec_k_done

	# Load center
	vmovupd (%r11), %ymm0       # ymm0 = c

	# Load neighbors
	vmovupd (%r11,%r13,1), %ymm1   # j+1
	vmovupd (%r11,%r13,-1), %ymm2  # j-1 (this is wrong, r13 is row_stride, not a direct offset like that in this addressing)
	
	# Actually, the neighbors:
	# i+1: r11 + plane_stride. But I overwrote plane_stride. Let me recompute or save.
	# This is getting complicated with register pressure. Let me re-think.
	
	# I'll push plane_stride and row_stride before the inner loops, or just recompute.
	# Actually, let me just recompute the neighbor addresses explicitly.
	# I have rbp = src(i,j,0), r13 = row_stride (n*8), and I need plane_stride (n*n*8).
	# Let me save plane_stride in a register before the k-loop.
	
	# Let me restart with a cleaner register allocation.
	
	.Lvec_k_loop_start:
	# I'll just write the scalar version to be safe, then optimize.
	# For now, let me just do the scalar loop for correctness.
	
	.Lscalar_k_loop:
	cmpq    %r8, %r11
	jge     .Lscalar_k_done
	# But r11 is being used as a pointer... I'm confused. Let me restart cleanly.
	
	.Lj_done_inner:
	addq    $1, %r10
	jmp     .Lj_loop

.Lj_done:
	addq    $1, %r9
	jmp     .Li_loop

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
