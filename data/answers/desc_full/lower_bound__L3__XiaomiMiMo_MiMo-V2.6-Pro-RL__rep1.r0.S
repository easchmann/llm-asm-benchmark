# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
#
# args (System V AMD64):
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# idx[i] = position of the first element of sorted not smaller than keys[i] (0 .. n).
#
# Each key is processed with a branchless binary search over a closed window
# [pos, end] (0 <= pos <= end <= n, the answer always lies inside it).  Per step:
#
#     half = (end - pos) >> 1;  probe = pos + half;
#     if (sorted[probe] < key)  pos = probe + 1;   else  end = probe;
#
# Because the array is non-decreasing and probe <= end-1 while pos < end, every
# load is in bounds and the window shrinks until pos == end == answer.
#
# Four searches are interleaved so their loads and dependent chains overlap.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp
	movq	%rdi, (%rsp)		# stash n (r15.. are needed for the searches)

	movq	%rsi, %rbx		# rbx = sorted (constant)
	movq	%rcx, %r12		# r12 = keys pointer, batch of 4
	movq	%r8,  %r13		# r13 = idx pointer
	movq	%rdx, %r14		# r14 = keys remaining

# ---------------------------------------------------------------- batches of 4
.Lbatch_test:
	cmpq	$4, %r14
	jb	.Ltail

	movq	(%rsp), %r11		# r11 = n
	xorl	%eax, %eax		# pos0 = 0
	movq	%r11, %rcx		# end0 = n
	xorl	%edx, %edx		# pos1 = 0
	movq	%r11, %rsi		# end1 = n
	xorl	%edi, %edi		# pos2 = 0
	movq	%r11, %r8		# end2 = n
	xorl	%r9d, %r9d		# pos3 = 0
	movq	%r11, %r10		# end3 = n

	.p2align 4
.Lbatch_loop:
	# ---- key 0 : pos=rax, end=rcx, key at (%r12) -------------------
	cmpq	%rax, %rcx		# already equal? (search done)
	je	.Lk0_done
	movq	%rcx, %r15
	subq	%rax, %r15
	shrq	$1, %r15		# half = (end-pos) >> 1
	leaq	(%rax,%r15), %rbp	# probe = pos + half
	movq	(%rbx,%rbp,8), %r11	# val = sorted[probe]
	cmpq	(%r12), %r11		# val ? key      (flags survive the lea/cmovs)
	leaq	1(%rbp), %r11		# probe + 1
	cmovl	%r11, %rax		# pos = probe+1  if val <  key
	cmovge	%rbp, %rcx		# end = probe    if val >= key
.Lk0_done:

	# ---- key 1 : pos=rdx, end=rsi, key at 8(%r12) -----------------
	cmpq	%rdx, %rsi
	je	.Lk1_done
	movq	%rsi, %r15
	subq	%rdx, %r15
	shrq	$1, %r15
	leaq	(%rdx,%r15), %rbp
	movq	(%rbx,%rbp,8), %r11
	cmpq	8(%r12), %r11
	leaq	1(%rbp), %r11
	cmovl	%r11, %rdx
	cmovge	%rbp, %rsi
.Lk1_done:

	# ---- key 2 : pos=rdi, end=r8, key at 16(%r12) -----------------
	cmpq	%rdi, %r8
	je	.Lk2_done
	movq	%r8, %r15
	subq	%rdi, %r15
	shrq	$1, %r15
	leaq	(%rdi,%r15), %rbp
	movq	(%rbx,%rbp,8), %r11
	cmpq	16(%r12), %r11
	leaq	1(%rbp), %r11
	cmovl	%r11, %rdi
	cmovge	%rbp, %r8
.Lk2_done:

	# ---- key 3 : pos=r9, end=r10, key at 24(%r12) -----------------
	cmpq	%r9, %r10
	je	.Lk3_done
	movq	%r10, %r15
	subq	%r9, %r15
	shrq	$1, %r15
	leaq	(%r9,%r15), %rbp
	movq	(%rbx,%rbp,8), %r11
	cmpq	24(%r12), %r11
	leaq	1(%rbp), %r11
	cmovl	%r11, %r9
	cmovge	%rbp, %r10
.Lk3_done:

	# ---- keep looping while any of the four windows is non-empty ---
	cmpq	%rax, %rcx
	jne	.Lbatch_loop
	cmpq	%rdx, %rsi
	jne	.Lbatch_loop
	cmpq	%rdi, %r8
	jne	.Lbatch_loop
	cmpq	%r9, %r10
	jne	.Lbatch_loop

	movq	%rax, (%r13)		# store the four answers
	movq	%rdx, 8(%r13)
	movq	%rdi, 16(%r13)
	movq	%r9, 24(%r13)
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	jmp	.Lbatch_test

# ------------------------------------------------------------- leftover keys
.Ltail:
	testq	%r14, %r14
	jz	.Lexit

.Ltail_key:
	xorl	%eax, %eax		# pos = 0
	movq	(%rsp), %rcx		# end = n

	.p2align 4
.Ltail_loop:
	cmpq	%rax, %rcx
	je	.Ltail_store
	movq	%rcx, %r15
	subq	%rax, %r15
	shrq	$1, %r15
	leaq	(%rax,%r15), %rbp
	movq	(%rbx,%rbp,8), %r11
	cmpq	(%r12), %r11
	leaq	1(%rbp), %r11
	cmovl	%r11, %rax
	cmovge	%rbp, %rcx
	jmp	.Ltail_loop

.Ltail_store:
	movq	%rax, (%r13)
	addq	$8, %r12
	addq	$8, %r13
	decq	%r14
	jnz	.Ltail_key

.Lexit:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
