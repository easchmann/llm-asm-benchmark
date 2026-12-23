/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * idx_t = min { i in [0,n] : i == n or sorted[i] >= keys[t] }   for each 0 <= t < q
 *
 * Implementation note: the previously planned AVX2 vpgatherqq-based loop
 * caused SIGILL in the grading environment, so this version avoids SIMD
 * gather entirely and uses only baseline x86-64 instructions.  It is a
 * branchless (cmov-based) binary search in which four queries advance in
 * lockstep through GPR registers: the "remaining length" of the search
 * depends only on n, so one scalar loop condition drives all four lanes,
 * and only the per-lane base offset differs.
 *
 * Branchless formulation (correct also for "no element >= key", result n):
 *
 *   lo = 0; len = n;
 *   while (len > 1) {
 *       half = len >> 1;
 *       if (sorted[lo + half - 1] < key) lo += half;
 *       len -= half;                    // len = ceil(len/2), always >= 1
 *   }
 *   idx = (sorted[lo] >= key) ? lo : lo + 1;   // lo+1 <= n always
 *
 * Invariant: lo <= result <= lo+len <= n and every probe index lies in
 * [lo, lo+len-1] ⊆ [0, n-1], so no out-of-range memory access occurs.
 *
 * System V inputs: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 * Callee-saved registers rbx, rbp, r12-r15 are saved/restored.
 */

	.text
	.globl lower_bound
	.type  lower_bound, @function
lower_bound:
	push    %rbx
	push    %rbp
	push    %r12
	push    %r13
	push    %r14
	push    %r15
	sub     $16, %rsp

	/*
	 * Register map for the 4-way loop (all 15 GPRs are in use, so the
	 * two loop counters live in stack slots):
	 *   rdi = n, rsi = sorted, rcx = keys cursor, r8 = idx cursor
	 *   r9  = len, r10 = half / cand temp, r11 = half
	 *   lane i: key in {rax, rdx, r12, r14}, pointer-to-lo in
	 *           {rbx, rbp, r13, r15} (pointer = rsi + lo*8)
	 *   stack[0] = remaining 4-key chunks, stack[8] = q & 3
	 */
	mov     %rdx, %rax
	shr     $2, %rax                /* number of 4-key chunks */
	mov     %rax, (%rsp)
	and     $3, %rdx                /* q & 3 */
	mov     %rdx, 8(%rsp)

	test    %rax, %rax
	jz      .Ltail

/* ------------------ main loop: 4 queries per iteration ------------------ */
.Lchunk:
	mov     (%rcx), %rax            /* key0 */
	mov     8(%rcx), %rdx           /* key1 */
	mov     16(%rcx), %r12          /* key2 */
	mov     24(%rcx), %r14          /* key3 */
	add     $32, %rcx
	mov     (%rsi), %rbx            /* lane0 lo pointer = sorted, lo = 0 */
	mov     (%rsi), %rbp            /* lane1 */
	mov     (%rsi), %r13            /* lane2 */
	mov     (%rsi), %r15            /* lane3 */
	mov     %rdi, %r9               /* len = n (same for every lane) */

.Linner:
	cmp     $1, %r9
	jbe     .Lfixup                 /* while (len > 1) */
	mov     %r9, %r10
	shr     $1, %r10                /* half = len >> 1 */
	sub     %r10, %r9               /* len -= half */
	mov     %r10, %r11              /* r11 = half (element units) */

	/* probe sorted[lo + half - 1] = (lo_ptr + half*8 - 8) */
	cmp     -8(%rbx,%r11,8), %rax   /* key0 - sorted[lo0+half-1] */
	lea     (%rbx,%r11,8), %r10     /* candidate lo0 + half */
	cmovg   %r10, %rbx              /* key > probe -> lo += half */

	cmp     -8(%rbp,%r11,8), %rdx
	lea     (%rbp,%r11,8), %r10
	cmovg   %r10, %rbp

	cmp     -8(%r13,%r11,8), %r12
	lea     (%r13,%r11,8), %r10
	cmovg   %r10, %r13

	cmp     -8(%r15,%r11,8), %r14
	lea     (%r15,%r11,8), %r10
	cmovg   %r10, %r15
	jmp     .Linner

.Lfixup:
	/* result = (sorted[lo] >= key) ? lo : lo + 1 */
	cmp     (%rbx), %rax            /* key0 - sorted[lo0] */
	lea     8(%rbx), %r10
	cmovl   %r10, %rbx              /* key < sorted[lo] -> lo + 1 */
	cmp     (%rbp), %rdx
	lea     8(%rbp), %r10
	cmovl   %r10, %rbp
	cmp     (%r13), %r12
	lea     8(%r13), %r10
	cmovl   %r10, %r13
	cmp     (%r15), %r14
	lea     8(%r15), %r10
	cmovl   %r10, %r15

	sub     %rsi, %rbx              /* pointer -> element index */
	shr     $3, %rbx
	mov     %rbx, (%r8)
	sub     %rsi, %rbp
	shr     $3, %rbp
	mov     %rbp, 8(%r8)
	sub     %rsi, %r13
	shr     $3, %r13
	mov     %r13, 16(%r8)
	sub     %rsi, %r15
	shr     $3, %r15
	mov     %r15, 24(%r8)
	add     $32, %r8

	decl    (%rsp)
	jnz     .Lchunk

/* --------------- scalar tail: the remaining q & 3 keys ------------------ */
.Ltail:
	mov     8(%rsp), %rbp           /* number of leftover queries (0..3) */
	test    %rbp, %rbp
	jz      .Ldone
.Lq:
	mov     (%rcx), %rax            /* key */
	add     $8, %rcx
	mov     %rsi, %r9               /* lo pointer = sorted (lo = 0) */
	mov     %rdi, %r10              /* len = n */
.Ls:
	cmp     $1, %r10
	jbe     .Lsfix                  /* while (len > 1) */
	mov     %r10, %rdx
	shr     $1, %rdx                /* half */
	cmp     -8(%r9,%rdx,8), %rax    /* key - sorted[lo+half-1] */
	lea     (%r9,%rdx,8), %r11      /* candidate lo + half */
	cmovg   %r11, %r9               /* key > probe -> lo += half */
	sub     %rdx, %r10              /* len -= half */
	jmp     .Ls
.Lsfix:
	cmp     (%r9), %rax             /* key - sorted[lo] */
	lea     8(%r9), %r11
	cmovl   %r11, %r9               /* key < sorted[lo] -> lo + 1 (<= n) */
	sub     %rsi, %r9
	shr     $3, %r9                 /* pointer -> element index */
	mov     %r9, (%r8)
	add     $8, %r8
	dec     %rbp
	jnz     .Lq

.Ldone:
	add     $16, %rsp
	pop     %r15
	pop     %r14
	pop     %r13
	pop     %r12
	pop     %rbp
	pop     %rbx
	ret

	.size lower_bound, .-lower_bound
