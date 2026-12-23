/* sort8.S */
	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
# rdi = n, rsi = a
# Sort each consecutive block of 8 long elements in ascending order, in place.
sort8:
	testq	%rdi, %rdi
	jle	.Ldone

	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rsi, %rdi, 8), %rdx	# end pointer (exclusive)

.Lgroup:
	movq	(%rsi),    %r8
	movq	8(%rsi),   %r9
	movq	16(%rsi),  %r10
	movq	24(%rsi),  %r11
	movq	32(%rsi),  %r12
	movq	40(%rsi),  %r13
	movq	48(%rsi),  %r14
	movq	56(%rsi),  %r15

	# Comparator macro: CMPX(loReg, hiReg) puts min in loReg, max in hiReg.
	# Implemented as: if (lo > hi) swap. Using cmov without branches.

	# We use rax and rcx as scratch. min/max via conditional moves:
	#   movq lo -> rax ; movq hi -> rcx
	#   cmpq rcx, rax  (i.e. cmp hi, lo: sets flags for lo ? hi)
	#   cmovg rax -> rcx_swap... 
	# Actually: if lo > hi, swap. Pre-swap copy:
	#   tlo = lo; thi = hi; if (tlo > thi) { tlo = hi; thi = lo; }
	# With cmov: 
	#   movq lo, rax
	#   movq hi, rcx
	#   cmpq rcx, rax
	#   jle 1f
	#   xchgq rax, rcx   (or two movs)
	# 1: movq rax, lo
	#    movq rcx, hi

	# --- Phase 1: (0,1)(2,3)(4,5)(6,7) ---
	movq %r8, %rax
	movq %r9, %rcx
	cmpq %rcx, %rax
	jle 1f
	xchgq %rax, %rcx
1:	movq %rax, %r8
	movq %rcx, %r9

	movq %r10, %rax
	movq %r11, %rcx
	cmpq %rcx, %rax
	jle 2f
	xchgq %rax, %rcx
2:	movq %rax, %r10
	movq %rcx, %r11

	movq %r12, %rax
	movq %r13, %rcx
	cmpq %rcx, %rax
	jle 3f
	xchgq %rax, %rcx
3:	movq %rax, %r12
	movq %rcx, %r13

	movq %r14, %rax
	movq %r15, %rcx
	cmpq %rcx, %rax
	jle 4f
	xchgq %rax, %rcx
4:	movq %rax, %r14
	movq %rcx, %r15

	# --- Phase 2: (0,2)(1,3)(4,6)(5,7) ---
	movq %r8, %rax
	movq %r10, %rcx
	cmpq %rcx, %rax
	jle 5f
	xchgq %rax, %rcx
5:	movq %rax, %r8
	movq %rcx, %r10

	movq %r9, %rax
	movq %r11, %rcx
	cmpq %rcx, %rax
	jle 6f
	xchgq %rax, %rcx
6:	movq %rax, %r9
	movq %rcx, %r11

	movq %r12, %rax
	movq %r14, %rcx
	cmpq %rcx, %rax
	jle 7f
	xchgq %rax, %rcx
7:	movq %rax, %r12
	movq %rcx, %r14

	movq %r13, %rax
	movq %r15, %rcx
	cmpq %rcx, %rax
	jle 8f
	xchgq %rax, %rcx
8:	movq %rax, %r13
	movq %rcx, %r15

	# --- Phase 3: (0,4)(1,5)(2,6)(3,7) ---
	movq %r8, %rax
	movq %r12, %rcx
	cmpq %rcx, %rax
	jle 9f
	xchgq %rax, %rcx
9:	movq %rax, %r8
	movq %rcx, %r12

	movq %r9, %rax
	movq %r13, %rcx
	cmpq %rcx, %rax
	jle 10f
	xchgq %rax, %rcx
10:	movq %rax, %r9
	movq %rcx, %r13

	movq %r10, %rax
	movq %r14, %rcx
	cmpq %rcx, %rax
	jle 11f
	xchgq %rax, %rcx
11:	movq %rax, %r10
	movq %rcx, %r14

	movq %r11, %rax
	movq %r15, %rcx
	cmpq %rcx, %rax
	jle 12f
	xchgq %rax, %rcx
12:	movq %rax, %r11
	movq %rcx, %r15

	# --- Phase 4: (0,2)(1,3)(4,6)(5,7) ---
	movq %r8, %rax
	movq %r10, %rcx
	cmpq %rcx, %rax
	jle 13f
	xchgq %rax, %rcx
13:	movq %rax, %r8
	movq %rcx, %r10

	movq %r9, %rax
	movq %r11, %rcx
	cmpq %rcx, %rax
	jle 14f
	xchgq %rax, %rcx
14:	movq %rax, %r9
	movq %rcx, %r11

	movq %r12, %rax
	movq %r14, %rcx
	cmpq %rcx, %rax
	jle 15f
	xchgq %rax, %rcx
15:	movq %rax, %r12
	movq %rcx, %r14

	movq %r13, %rax
	movq %r15, %rcx
	cmpq %rcx, %rax
	jle 16f
	xchgq %rax, %rcx
16:	movq %rax, %r13
	movq %rcx, %r15

	# --- Phase 5: (0,1)(2,3)(4,5)(6,7) ---
	movq %r8, %rax
	movq %r9, %rcx
	cmpq %rcx, %rax
	jle 17f
	xchgq %rax, %rcx
17:	movq %rax, %r8
	movq %rcx, %r9

	movq %r10, %rax
	movq %r11, %rcx
	cmpq %rcx, %rax
	jle 18f
	xchgq %rax, %rcx
18:	movq %rax, %r10
	movq %rcx, %r11

	movq %r12, %rax
	movq %r13, %rcx
	cmpq %rcx, %rax
	jle 19f
	xchgq %rax, %rcx
19:	movq %rax, %r12
	movq %rcx, %r13

	movq %r14, %rax
	movq %r15, %rcx
	cmpq %rcx, %rax
	jle 20f
	xchgq %rax, %rcx
20:	movq %rax, %r14
	movq %rcx, %r15

	# --- Phase 6: (1,4)(2,5)(3,6) ---
	movq %r9, %rax
	movq %r12, %rcx
	cmpq %rcx, %rax
	jle 21f
	xchgq %rax, %rcx
21:	movq %rax, %r9
	movq %rcx, %r12

	movq %r10, %rax
	movq %r13, %rcx
	cmpq %rcx, %rax
	jle 22f
	xchgq %rax, %rcx
22:	movq %rax, %r10
	movq %rcx, %r13

	movq %r11, %rax
	movq %r14, %rcx
	cmpq %rcx, %rax
	jle 23f
	xchgq %rax, %rcx
23:	movq %rax, %r11
	movq %rcx, %r14

	# --- Phase 7: (2,4)(3,5) ---
	movq %r10, %rax
	movq %r12, %rcx
	cmpq %rcx, %rax
	jle 24f
	xchgq %rax, %rcx
24:	movq %rax, %r10
	movq %rcx, %r12

	movq %r11, %rax
	movq %r13, %rcx
	cmpq %rcx, %rax
	jle 25f
	xchgq %rax, %rcx
25:	movq %rax, %r11
	movq %rcx, %r13

	# --- Phase 8: (1,2)(3,4)(5,6) ---
	movq %r9, %rax
	movq %r10, %rcx
	cmpq %rcx, %rax
	jle 26f
	xchgq %rax, %rcx
26:	movq %rax, %r9
	movq %rcx, %r10

	movq %r11, %rax
	movq %r12, %rcx
	cmpq %rcx, %rax
	jle 27f
	xchgq %rax, %rcx
27:	movq %rax, %r11
	movq %rcx, %r12

	movq %r13, %rax
	movq %r14, %rcx
	cmpq %rcx, %rax
	jle 28f
	xchgq %rax, %rcx
28:	movq %rax, %r13
	movq %rcx, %r14

	movq %r8,   (%rsi)
	movq %r9,   8(%rsi)
	movq %r10,  16(%rsi)
	movq %r11,  24(%rsi)
	movq %r12,  32(%rsi)
	movq %r13,  40(%rsi)
	movq %r14,  48(%rsi)
	movq %r15,  56(%rsi)

	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lgroup

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12

.Ldone:
	ret
	.size	sort8, .-sort8
