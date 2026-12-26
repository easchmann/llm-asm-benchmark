	.text
	.globl bicg
	.type bicg, @function
bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V x86-64 calling convention:
	# arg0 (rdi): m
	# arg1 (rsi): n
	# arg2 (rdx): A
	# arg3 (rcx): s
	# arg4 (r8):  q
	# arg5 (r9):  p
	# arg6 (rsp+8 after prologue): r

	# Prologue
	push    %rbp
	mov     %rsp, %rbp
	push    %rbx
	push    %r12
	push    %r13
	push    %r14
	push    %r15
	push    %r10
	push    %r11

	# Save arguments to callee-saved / other registers
	mov     %rdi, %r12    # r12 = m
	mov     %rsi, %r13    # r13 = n
	mov     %rdx, %r14    # r14 = A
	mov     %rcx, %r15    # r15 = s
	mov     %r8,  %rbx    # rbx = q
	mov     %r9,  %r10    # r10 = p
	# 7th argument r is at 8(%rsp) after prologue (since we pushed 8 things)
	# Actually after 7 pushes: rsp points to saved r11.
	# Let's count:
	# push rbp -> 1
	# push rbx -> 2
	# push r12 -> 3
	# push r13 -> 4
	# push r14 -> 5
	# push r15 -> 6
	# push r10 -> 7
	# push r11 -> 8
	# So after 8 pushes, rsp points to saved r11.
	# The original rsp+0 was the first 64-bit local or first arg beyond 6? 
	# Actually, 7th arg was at original_rbp+8 (or original_rsp+8 in System V).
	# After push rbp, rsp = original_rbp - 8
	# After 7 more pushes, rsp = original_rbp - 8 - 7*8 = original_rbp - 64
	# The 7th arg was at original_rbp + 8.
	# So from current rsp: original_rbp = current_rsp + 64
	# 7th arg = original_rbp + 8 = current_rsp + 64 + 8 = current_rsp + 72
	# Wait, let me re-examine. 
	# In System V, for functions with <=6 integer/pointer args, they are in registers.
	# 7th arg is on stack at %rsp + 0 (in the caller's perspective before call).
	# After call, the first push is rbp.
	# Let's just load it relative to %rsp carefully.
	# Actually, it's easier to just use a different approach. Let me re-save r.
	# The 7th argument is at (%rsp) of the caller. After we do push %rbp, 
	# the 7th arg is at 8(%rsp) if we consider that %rsp was decremented by 8 for rbp.
	# No: caller's %rsp pointed to 7th arg. We push %rbp, so our %rsp = caller's %rsp - 8.
	# So 7th arg is at 8(%rsp) at this point (after just push rbp, before other pushes).
	# But I've done more pushes. Let me just reload from the right offset.
	# After all 8 pushes (rbp, rbx, r12, r13, r14, r15, r10, r11):
	# Current rsp = caller_rbp - 8 - 7*8 = caller_rbp - 64 (since rbp was pushed first, taking 8)
	# Wait, 1 + 7 = 8 pushes total. Each is 8 bytes. So rsp moved down by 64.
	# Caller's 7th arg was at caller_rbp + 8 (where caller_rbp is the rsp at function entry, i.e., original rsp).
	# Original rsp = current rsp + 64.
	# 7th arg = original rsp + 8 = current rsp + 72.
	mov     72(%rsp), %r11  # r11 = r pointer

	# Zero constant
	movsd   .Lzero(%rip), %xmm0

	# Initialize s[0..m-1] = 0.0
	cmp     $0, %r12
	jle     .Ls_done
	mov     $0, %rcx         # index for s init
.Ls_loop:
	cmp     %r12, %rcx
	jge     .Ls_done
	movsd   %xmm0, (%r15,%rcx,8)
	addl    $1, %rcx
	jmp     .Ls_loop
.Ls_done:

	# Outer loop: i = 0 to n-1
	mov     $0, %rax
.Louter:
	cmp     %r13, %rax
	jge     .Louter_end

	# q[i] = 0.0
	movsd   %xmm0, (%rbx,%rax,8)

	# Load r[i]
	mov     %rax, %rdx       # temp for row offset
	shl     $3, %rdx         # rdx = i * 8
	movsd   (%r11,%rdx), %xmm5  # xmm5 = r[i]

	# Inner loop: j = 0 to m-1
	mov     $0, %rcx         # j = 0
.Linner:
	cmp     %r12, %rcx
	jge     .Linner_end

	# A[i*m + j]
	# row offset = i * m * 8 = rax * r12 * 8
	# We have i in rax, m in r12
	# Compute (i*m + j) * 8
	# = (rax * r12 + rcx) * 8
	# = rax*r12*8 + rcx*8
	# Let's compute base offset for row i: i*m*8
	mov     %rax, %rdx
	imul    %r12, %rdx       # rdx = i * m
	shl     $3, %rdx         # rdx = i * m * 8
	# A[i*m + j] is at r14 + rdx + rcx*8
	lea     (%r14,%rdx,%rcx,8), %rsi  # rsi = &A[i*m+j]
	movsd   (%rsi), %xmm2       # xmm2 = A[i*m+j]

	# s[j] += r[i] * A[i*m+j]
	mulsd   %xmm2, %xmm5        # xmm5 = r[i] * A[i*m+j]
	# s is in r15, index rcx
	addsd   %xmm5, (%r15,%rcx,8)  # s[j] += xmm5

	# q[i] += A[i*m+j] * p[j]
	mov     %rcx, %rdx          # rdx = j
	shl     $3, %rdx            # rdx = j * 8
	movsd   (%r10,%rdx), %xmm3  # xmm3 = p[j]
	mulsd   %xmm2, %xmm3        # xmm3 = A[i*m+j] * p[j]
	addsd   %xmm3, (%rbx,%rax,8) # q[i] += xmm3

	incl    %rcx
	jmp     .Linner
.Linner_end:

	incl    %rax
	jmp     .Louter
.Louter_end:

	# Epilogue
	leave
	ret

	.size bicg, .-bicg

	.section .rodata
	.align 8
	.Lzero:
		.quad 0.0
	.size .Lzero, 8
	.text

	.section .note.GNU-stack,"",@progbits
