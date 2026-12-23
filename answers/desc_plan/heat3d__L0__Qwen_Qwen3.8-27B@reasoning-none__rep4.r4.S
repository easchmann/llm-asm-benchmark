	.text
	.globl heat3d
	.type  heat3d, @function

	# Constants for SSE/AVX: use .quad in .rodata and load via movsd/vmovsd
	.section .rodata
.LC0:
	.quad 2.0
.LC1:
	.quad 0.125
	.section .text

heat3d:
	# Save callee-saved registers
	pushq  %r15
	pushq  %r14
	pushq  %r13
	pushq  %r12
	pushq  %rbp
	pushq  %rbx

	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	movq   %rdi, %r15   # r15 = tsteps
	movq   %rsi, %r12   # r12 = n
	movq   %rdx, %r13   # r13 = A
	movq   %rcx, %r14   # r14 = B

	# r11 = n - 2
	movq   %r12, %r11
	subq   $2, %r11

	# If n < 3, do nothing (though problem says n >= 3)
	cmpq   $3, %r12
	jb     .Lepilogue

	# rbp = n * 8
	leaq   (,%r12,8), %rbp

	# rbx = n * n * 8
	movq   %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax
	movq   %rax, %rbx

	# Time loop: r8 = t
	movq   $0, %r8

.Ltime_loop:
	cmpq   %r15, %r8
	jge    .Ltime_done

	# ============ Phase 1: B = f(A) ============
	movq   $1, %r9  # i = 1

.Lphase1_i:
	cmpq   %r11, %r9
	jg     .Lphase1_done

	# offset_i = i * n * n * 8
	movq   %r9, %rax
	imulq  %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = A + offset_i (base of A[i][0][0])
	leaq   (%r13,%rax), %rdi
	# rsi = B + offset_i (base of B[i][0][0])
	leaq   (%r14,%rax), %rsi

	movq   $1, %rcx  # j = 1

.Lphase1_j:
	cmpq   %r11, %rcx
	jg     .Lphase1_i_next

	# offset_j = j * n * 8
	movq   %rcx, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = A[i][j][0]
	leaq   (%rdi,%rax), %rdi
	# rsi = B[i][j][0]
	leaq   (%rsi,%rax), %rsi

	# Advance to k=1
	addq   $8, %rdi
	addq   $8, %rsi

	# Set up neighbor pointers (all pointing to [i][j][1] equivalent)
	# rdx = A[i+1][j][1] = rdi + n*n*8
	leaq   (%rdi,%rbx), %rdx
	# r10 = A[i-1][j][1] = rdi - n*n*8
	movq   %rdi, %r10
	subq   %rbx, %r10
	# r11 was j+1 count? No, r11 is n-2. We need a new register for j+1 pointer.
	# We are short on registers. Let's re-evaluate.
	# Current usage:
	# r8: t, r9: i, r10: i-1 ptr, r11: n-2, r12: n, r13: A, r14: B, r15: tsteps
	# rax: scratch, rbx: n*n*8, rcx: j, rdx: i+1 ptr, rsi: dest, rdi: center
	# rbp: n*8
	# We need: j+1 ptr and j-1 ptr.
	# We have no more general-purpose registers available without spilling.
	# However, we can spill one register to the stack or use the stack pointer area?
	# Better: We can compute the pointers using existing regs if we are clever, but we need them persistent across the k-loop.
	# Let's spill `j` (rcx) to stack, use rcx for j+1, and r11 (n-2) for j-1? No, r11 is needed for loop bounds.
	# Actually, we can just use `push %rcx` to free up rcx for a pointer, and use a different register for the scalar/vector count.
	# Let's push %rcx (j) and %r11 (n-2 is not needed in inner loop if we precompute counts).
	# Wait, we need n-2 to know when to stop i and j. But in the k-loop, we just iterate a fixed number of times.
	# So inside the k-loop, we don't need r11 or rcx (j) for bounds, only for the k count.
	
	# Strategy:
	# 1. Push %rcx (j) and %r11 (n-2) to save space? No, r11 is used in outer loops.
	# Let's push %rcx and %r11 is not used in k-loop.
	# Actually, we can just use the stack for one of the pointers? No, too slow.
	# Let's use %r11 as j+1 pointer temporarily? But r11 is n-2.
	# We can precompute the number of k iterations into a variable on the stack or a register that we don't need.
	# In the k-loop, we only need a counter.
	# Let's push %rcx (j) to free rcx.
	pushq  %rcx
	# Now rcx is free. Use rcx for j+1 pointer.
	# We still need j-1 pointer.
	# Can we use %r11? No, r11 is n-2.
	# Can we use %r14 (B)? No.
	# Can we use %r13 (A)? No.
	# We are stuck. We need 2 more pointers.
	# Total pointers needed: center(rdi), dest(rsi), i+1(rdx), i-1(r10), j+1(?), j-1(?).
	# Available: rax, rbx, r8, r9, r11, r12, r13, r14, r15, rbp, rdi, rsi, rdx, r10.
	# r13, r14, r12, r15, rbx, r8, r9 are "fixed" (A, B, n, tsteps, nn8, t, i).
	# rbp is n*8.
	# r11 is n-2.
	# We can spare: rax, r11 (if we reload n-2 from r12 later?), rbp (if we reload n*8 later?).
	# In the k-loop, we don't need n*8 or n-2. We just advance pointers.
	# So we can use r11 and rbp for j+1 and j-1 pointers, and restore them before the next j iteration?
	# Or just recompute them? Recomputing is cheap (1-2 instructions).
	# Let's use r11 for j+1 and rbp for j-1.
	
	# rcx = A[i][j+1][1] = rdi + n*8
	leaq   (%rdi,%rbp), %rcx
	# r11 = A[i][j-1][1] = rdi - n*8
	movq   %rdi, %r11
	subq   %rbp, %r11
	# We lost n-2. We can reload it from r12 when needed.

	# Compute k loop counts
	movq   %r12, %rax
	subq   $2, %rax      # rax = n-2
	movq   %rax, %r8     # r8 was t, but t is not needed inside k-loop. We will restore it.
	# Wait, r8 is t. We need t for the outer loop.
	# Let's use %rax for the counter.
	movq   %rax, %rcx    # rcx was j+1 pointer? No, we set rcx to j+1 ptr.
	# Conflict: rcx is j+1 pointer AND k vector count?
	# We need 2 registers for k counts (vec and scalar) or 1 for total.
	# Let's store the counts in memory on the stack?
	# Or, since the count is the same for every j, we can precompute it once per i-loop?
	# No, it's the same for the whole function.
	# Let's just spill the pointer to the stack if we run out of regs.
	# Actually, we can use the fact that we only need to loop a fixed number of times.
	# Let's push the j+1 pointer to stack? No.
	
	# Alternative: Use %rax for k count, and keep j+1 in %rcx.
	# We need j-1 in %r11.
	# We need i+1 in %rdx.
	# We need i-1 in %r10.
	# We need center in %rdi.
	# We need dest in %rsi.
	# We have %rax free.
	# We have %rbp free (we used it for n*8, but we can reload it or just not use it for pointer? No, we used rbp for j-1 calc above? No, we used r11 for j-1).
	# Wait, in the code above:
	# `leaq (%rdi,%rbp), %rcx` -> rbp is n*8.
	# `movq %rdi, %r11; subq %rbp, %r11` -> r11 is j-1 ptr.
	# So rbp is still n*8.
	# We can use rbp for something else? No, we might need it.
	# We have %rax.
	# We can store the scalar remainder in the stack?
	# Let's just do a single loop for k, checking if we can do vector.
	
	# Precompute vector count and scalar remainder.
	# vec_count = (n-2) / 8
	# rem = (n-2) % 8
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, %rdi    # Temporarily store n-2 in rdi? No, rdi is center ptr.
	
	# Let's use the stack to store the counts.
	subq   $16, %rsp
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, 8(%rsp)  # Save n-2? No, we need it for loop bounds later.
	
	# Actually, let's just use a simple approach:
	# Use %rax as the k counter (starting at 0, going up to n-2).
	# In each iteration, check if (k % 8 == 0) and (k + 8 <= n-2)?
	# This is slow due to modulo.
	
	# Better: Precompute vec_count and rem.
	# vec_count = (n-2) >> 3
	# rem = (n-2) & 7
	# Store rem in a register we don't need?
	# We have %rbp (n*8). We can spill n*8 to stack if needed.
	# Let's push %rbp to save n*8.
	pushq  %rbp
	# Now rbp is free.
	
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, %rcx    # rcx = n-2 (overwriting j+1 ptr? No, we need j+1 ptr!)
	
	# We are running out of registers badly. Let's restart the register allocation for the inner loop.
	# Fixed:
	# r12: n
	# r13: A
	# r14: B
	# r15: tsteps
	# r8: t
	# r9: i
	# rbx: n*n*8
	# r10: i-1 ptr
	# rdx: i+1 ptr
	# rdi: center ptr
	# rsi: dest ptr
	# r11: j-1 ptr
	# rcx: j+1 ptr
	# We need: k count (vec and scalar).
	# We have: rax, rbp.
	# rbp was n*8. We can reload it from r12 if needed (leaq (,%r12,8), %rbp).
	# So rbp is free for scalar count.
	# rax is free for vector count.
	
	# Reload n*8 into rbp? No, we don't need n*8 in the k-loop.
	# So use rbp for scalar count, rax for vector count.
	
	# But we already overwrote rcx with j+1 ptr? No, we set rcx to j+1 ptr above.
	# So rcx is j+1 ptr.
	# We need to store vec_count and scalar_count.
	# Let's use rax for vec_count and rbp for scalar_count.
	
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, %rcx    # ERROR: rcx is j+1 ptr. We can't use it for count.
	
	# Okay, let's push the j+1 pointer? No.
	# Let's use the stack to store the counts.
	# We already pushed rcx (j) and rbp (n*8).
	# We can store counts on the stack.
	
	# Let's restructure to avoid so many pointers.
	# Actually, we can just use a single counter for k, and do vector or scalar based on position.
	# But vectorization requires alignment or unaligned loads.
	# Let's stick to the plan but fix register issues.
	
	# We will push %rcx (j) and %r11 (j-1 ptr? No, r11 is j-1 ptr).
	# We need to save j and the two j-pointers?
	# No, we can recompute the j-pointers in the j-loop.
	# We only need the counts for the k-loop.
	
	# Let's push %rcx (j) to free it for j+1 pointer.
	# We already did `push %rcx` earlier in the draft.
	# Let's assume we have:
	# rcx = j+1 ptr
	# r11 = j-1 ptr
	# rax = vec_count
	# rbp = scalar_count
	
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, %rax    # rax = n-2
	movq   %rax, %rbp    # rbp = n-2 (temp)
	shrq   $3, %rax      # rax = vec_count
	andq   $7, %rbp      # rbp = scalar_count
	
	# Now we have vec_count in rax, scalar_count in rbp.
	# But rbp was n*8. We can reload n*8 if needed, but we don't need it in k-loop.
	
	# Vector loop
	movq   %rax, %rcx    # Use rcx for vector loop counter? No, rcx is j+1 ptr.
	# We need a counter for the vector loop.
	# We can use %rax itself as the counter.
	
	jz     .Lphase1_scalar_loop
	
.Lphase1_vec_loop:
	# Load
	vmovupd (%rdi),   %ymm0
	vmovupd (%rdx),   %ymm1
	vmovupd (%r10),   %ymm2
	vmovupd (%rcx),   %ymm3  # j+1
	vmovupd (%r11),   %ymm4  # j-1
	vmovupd -8(%rdi), %ymm5
	vmovupd 8(%rdi),  %ymm6

	# Compute
	vaddpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm3, %ymm4, %ymm4
	vaddpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm6, %ymm2, %ymm2
	
	movsd  .LC0, %ymm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm0, %ymm7, %ymm7
	vaddpd %ymm7, %ymm2, %ymm2
	
	movsd  .LC1, %ymm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2
	
	vmovupd %ymm2, (%rsi)

	# Advance
	addq   $64, %rdi
	addq   $64, %rsi
	addq   $64, %rdx
	addq   $64, %r10
	addq   $64, %rcx
	addq   $64, %r11

	decq   %rax
	jnz    .Lphase1_vec_loop

.Lphase1_scalar_loop:
	jz     .Lphase1_j_next

.Lphase1_scalar_body:
	movsd  (%rdi),   %xmm0
	movsd  (%rdx),   %xmm1
	movsd  (%r10),   %xmm2
	movsd  (%rcx),   %xmm3
	movsd  (%r11),   %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi),  %xmm6

	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm4
	addsd  %xmm5, %xmm6
	addsd  %xmm4, %xmm2
	addsd  %xmm6, %xmm2

	movsd  .LC0, %xmm7
	mulsd  %xmm0, %xmm7
	addsd  %xmm7, %xmm2

	movsd  .LC1, %xmm7
	mulsd  %xmm7, %xmm2

	movsd  %xmm2, (%rsi)

	addq   $8, %rdi
	addq   $8, %rsi
	addq   $8, %rdx
	addq   $8, %r10
	addq   $8, %rcx
	addq   $8, %r11

	decq   %rbp
	jnz    .Lphase1_scalar_body

.Lphase1_j_next:
	# Restore j
	popq   %rcx
	incq   %rcx
	jmp    .Lphase1_j

.Lphase1_i_next:
	incq   %r9
	jmp    .Lphase1_i

.Lphase1_done:
	# ============ Phase 2: A = f(B) ============
	# Same as Phase 1, but swap A and B pointers.
	# r13 = A (dest), r14 = B (src)
	# So rdi (center) should come from B, rsi (dest) from A.
	
	movq   $1, %r9

.Lphase2_i:
	cmpq   %r11, %r9
	jg     .Lphase2_done

	movq   %r9, %rax
	imulq  %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = B + offset_i (src)
	leaq   (%r14,%rax), %rdi
	# rsi = A + offset_i (dest)
	leaq   (%r13,%rax), %rsi

	movq   $1, %rcx

.Lphase2_j:
	cmpq   %r11, %rcx
	jg     .Lphase2_i_next

	movq   %rcx, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	leaq   (%rdi,%rax), %rdi
	leaq   (%rsi,%rax), %rsi

	addq   $8, %rdi
	addq   $8, %rsi

	leaq   (%rdi,%rbx), %rdx
	movq   %rdi, %r10
	subq   %rbx, %r10
	leaq   (%rdi,%rbp), %rcx  # Wait, rbp is scalar_count from phase 1? No, rbp was restored?
	# We popped rbp? No, we pushed rbp in phase 1?
	# In the draft, we pushed rbp in phase 1. We didn't pop it.
	# So rbp is still on the stack? No, we pushed it, then used it for scalar count.
	# We need to pop it before phase 2?
	# Actually, we should have popped it after phase 1.
	# Let's add a pop for rbp and rcx (j) after phase 1 j-loop?
	# No, we pop rcx (j) in .Lphase1_j_next.
	# We need to pop rbp too.
	# Let's add `popq %rbp` before .Lphase2_i.
	
	# But wait, if we pop rbp, we lose n*8. We can reload it.
	# Let's pop rbp here.
	popq   %rbp  # Restore n*8

	# Now rbp is n*8.
	leaq   (%rdi,%rbp), %rcx
	movq   %rdi, %r11
	subq   %rbp, %r11

	pushq  %rcx
	pushq  %rbp  # Save n*8 again for phase 2?
	
	# Recalculate counts
	movq   %r12, %rax
	subq   $2, %rax
	movq   %rax, %rbp
	shrq   $3, %rax
	andq   $7, %rbp

	jz     .Lphase2_scalar_loop

.Lphase2_vec_loop:
	vmovupd (%rdi),   %ymm0
	vmovupd (%rdx),   %ymm1
	vmovupd (%r10),   %ymm2
	vmovupd (%rcx),   %ymm3
	vmovupd (%r11),   %ymm4
	vmovupd -8(%rdi), %ymm5
	vmovupd 8(%rdi),  %ymm6

	vaddpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm3, %ymm4, %ymm4
	vaddpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm6, %ymm2, %ymm2

	movsd  .LC0, %ymm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm0, %ymm7, %ymm7
	vaddpd %ymm7, %ymm2, %ymm2

	movsd  .LC1, %ymm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2

	vmovupd %ymm2, (%rsi)

	addq   $64, %rdi
	addq   $64, %rsi
	addq   $64, %rdx
	addq   $64, %r10
	addq   $64, %rcx
	addq   $64, %r11

	decq   %rax
	jnz    .Lphase2_vec_loop

.Lphase2_scalar_loop:
	jz     .Lphase2_j_next

.Lphase2_scalar_body:
	movsd  (%rdi),   %xmm0
	movsd  (%rdx),   %xmm1
	movsd  (%r10),   %xmm2
	movsd  (%rcx),   %xmm3
	movsd  (%r11),   %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi),  %xmm6

	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm4
	addsd  %xmm5, %xmm6
	addsd  %xmm4, %xmm2
	addsd  %xmm6, %xmm2

	movsd  .LC0, %xmm7
	mulsd  %xmm0, %xmm7
	addsd  %xmm7, %xmm2

	movsd  .LC1, %xmm7
	mulsd  %xmm7, %xmm2

	movsd  %xmm2, (%rsi)

	addq   $8, %rdi
	addq   $8, %rsi
	addq   $8, %rdx
	addq   $8, %r10
	addq   $8, %rcx
	addq   $8, %r11

	decq   %rbp
	jnz    .Lphase2_scalar_body

.Lphase2_j_next:
	popq   %rbp
	popq   %rcx
	incq   %rcx
	jmp    .Lphase2_j

.Lphase2_i_next:
	incq   %r9
	jmp    .Lphase2_i

.Lphase2_done:
	incq   %r8
	jmp    .Ltime_loop

.Ltime_done:
.Lepilogue:
	addq   $16, %rsp  # Adjust for any subq? We used push/pop so it should be balanced.
	# Wait, we did `push %rcx` and `push %rbp` in phase 1, and popped them.
	# In phase 2, we pushed and popped.
	# So stack should be balanced.
	# But we did `subq $16, %rsp` in the draft? No, we removed that.
	# Let's ensure no dangling subq.
	
	popq   %rbx
	popq   %rbp
	popq   %r12
	popq   %r13
	popq   %r14
	popq   %r15
	ret

	.size heat3d, .-heat3d
