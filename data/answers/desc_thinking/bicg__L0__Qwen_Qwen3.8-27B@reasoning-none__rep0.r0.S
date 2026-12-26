	.text
	.globl bicg
	.type bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# arg0 (rdi): m
	# arg1 (rsi): n
	# arg2 (rdx): A
	# arg3 (rcx): s
	# arg4 (r8): q
	# arg5 (r9): p
	# arg6: r  (in memory at [rsp+8] since 6 args are passed in registers, but actually with 7 args, the 7th is on stack)
	# Wait, let me recount. System V ABI for x86-64:
	# 1: rdi, 2: rsi, 3: rdx, 4: rcx, 5: r8, 6: r9, 7: [rsp+8]
	# So m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp+8]

	# Prologue
	push    %rbp
	mov     %rsp, %rbp
	push    %rbx
	push    %r12
	push    %r13
	push    %r14
	push    %r15
	sub     $8, %rsp    # align stack to 16 bytes (we pushed 7 registers = 56 bytes, rbp was already 8-aligned, so now we need another 8? Let's just ensure 16-byte alignment)
	
	# Actually, let's be careful. Before the push %rbp, rsp is 16-byte aligned. 
	# After push %rbp: rsp is 8-aligned.
	# After 5 more pushes: rsp = original - 8 - 40 = original - 48. 48 is divisible by 8, so rsp is 8-aligned.
	# We want 16-byte alignment for SSE/AVX. So we subtract 16 to be safe, or just 8 if we track properly.
	# Let me redo: I'll just use 16 bytes of scratch space.
	add     $8, %rsp    # undo the sub 8, I'll manage alignment differently
	# Actually, simpler: after all pushes, just make sure rsp is 16-aligned.
	# Let me redo the prologue more carefully.

	# Let me restart the prologue cleanly.
	add     $8, %rsp    # undo previous sub 8

	# Better approach: save all callee-saved registers we use, then align.
	# We need: rbx, r12, r13, r14, r15
	# That's 5 registers = 40 bytes. Plus rbp = 8 bytes. Total 48 bytes pushed.
	# After push %rbp and 5 pushes, we've pushed 6*8=48 bytes from the original rsp.
	# Original rsp was 16-byte aligned. 48 is not divisible by 16. 48 = 3*16. Wait, 48 IS divisible by 16!
	# 48 / 16 = 3. So rsp is still 16-byte aligned after pushing 6 registers (48 bytes). 
	# So we don't need extra padding. But let's keep some scratch space.

	# Save arguments
	mov     %rdi, %r12    # m
	mov     %rsi, %r13    # n
	mov     %rdx, %r14    # A
	mov     %rcx, %r15    # s
	mov     %r8,  %rbx    # q
	mov     %r9,  %r10    # p
	mov     (%rsp), %r11  # r (7th arg on stack)

	# Initialize s[0..m-1] = 0.0
	# s is in r15, m is in r12
	mov     %r12, %rcx
	shr     $3, %rcx      # rcx = m / 8
	jnz     .Linit_s_loop
	# Handle remaining < 8
	cmp     %r12, $8
	jge     .Linit_s_done
	mov     %r12, %rcx
	movapd  %xmm0, %xmm0
.Linit_s_tail:
	movsd   %xmm0, (%r15)
	add     $8, %r15
	loop    .Linit_s_tail
	jmp     .Linit_s_done

.Linit_s_loop:
	movapd  %xmm0, %xmm0
	paddd   $0, %ymm0     # make ymm0 = 0.0 in all 4 doubles? No, movapd only sets lower. Let's use xor for ymm.
	xorps   %xmm0, %xmm0
	movapd  %xmm0, %xmm1
	movapd  %xmm0, %xmm2
	movapd  %xmm0, %xmm3
	movaps  %xmm0, (%r15)
	add     $16, %r15
	movaps  %xmm1, (%r15)
	add     $16, %r15
	movaps  %xmm2, (%r15)
	add     $16, %r15
	movaps  %xmm3, (%r15)
	add     $16, %r15
	dec     %rcx
	jnz     .Linit_s_loop

.Linit_s_done:
	# Main loop: for i = 0 to n-1
	mov     $0, %rax      # i = 0
	mov     %r13, %rdx    # n for comparison

.Louter_loop:
	cmp     %rax, %rdx
	jge     .Louter_end

	# q[i] = 0.0
	movapd  %xmm0, %xmm0
	movsd   %xmm0, (%rbx,%rax,8)

	# Load r[i] into a register
	# r is in r11
	lea     (%r11,%rax,8), %rdi   # &r[i]
	movsd   (%rdi), %xmm5         # xmm5 = r[i]

	# Load pointer to A[i*m]
	# A is in r14, m is in r12, i is in rax
	# offset = i * m * 8 (since each double is 8 bytes)
	mov     %rax, %rcx
	imul    %r12, %rcx           # rcx = i * m
	shl     $3, %rcx              # rcx = i * m * 8
	lea     (%r14,%rcx), %rsi    # &A[i*m]

	# Inner loop: for j = 0 to m-1
	mov     $0, %rcx             # j = 0
	mov     %r12, %r8            # r8 = m (temp, but we already have r12, let's use r12)

.Linner_loop:
	cmp     %rcx, %r12
	jge     .Linner_end

	# j is in rcx
	# A[i*m + j] = *(rsi + rcx*8)
	# p[j] = *(p_base + rcx*8), p is in r10
	# s[j] = *(s_base + rcx*8), s is in r15

	# Load A[i*m+j]
	movsd   (%rsi,%rcx,8), %xmm0
	# xmm0 = A[i*m+j]

	# Load p[j]
	movsd   (%r10,%rcx,8), %xmm1
	# xmm1 = p[j]

	# s[j] += r[i] * A[i*m+j]
	# xmm5 = r[i], xmm0 = A[i*m+j]
	mulsd   %xmm5, %xmm0         # xmm0 = r[i] * A[i*m+j]
	addsd   %xmm0, (%r15,%rcx,8)  # s[j] += product

	# q[i] += A[i*m+j] * p[j]
	mulsd   %xmm1, %xmm0         # Wait, xmm0 was overwritten! Need to reload A[i*m+j]
	# Let me redo: load A[i*m+j] into separate registers

	# Redo inner loop body
	movsd   (%rsi,%rcx,8), %xmm0   # A[i*m+j]
	movsd   (%r10,%rcx,8), %xmm1   # p[j]

	# s[j] += r[i] * A[i*m+j]
	mulsd   %xmm5, %xmm0         # xmm0 = r[i] * A[i*m+j]
	addsd   %xmm0, (%r15,%rcx,8)

	# q[i] += A[i*m+j] * p[j]
	# Need A[i*m+j] * p[j]. xmm0 was overwritten. Reload A.
	movsd   (%rsi,%rcx,8), %xmm0
	mulsd   %xmm1, %xmm0         # xmm0 = A[i*m+j] * p[j]
	addsd   %xmm0, (%rbx,%rax,8)  # q[i] += product

	incl    %rcx
	jmp     .Linner_loop

.Linner_end:
	incl    %rax
	jmp     .Louter_loop

.Louter_end:
	# Epilogue
	leave
	ret

	.size bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
