/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each key t: idx_t = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * Vectorized branchless binary search: 4 queries (one AVX2 ymm qword lane each)
 * advance in lockstep.  The search "length" depends only on n, so the loop trip
 * count is a single scalar condition; only the per-lane base offset differs.
 *
 *   lo = 0; len = n;
 *   while (len > 1):
 *       half = len >> 1
 *       if sorted[lo + half - 1] < key: lo += half
 *       len -= half
 *   idx = (sorted[lo] >= key) ? lo : lo + 1
 *
 * Invariant: lo <= result <= lo + len <= n, so every gather index is within
 * [0, n-1] and a full-mask gather can never fault spuriously.
 *
 * System V inputs: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
 * Only volatile registers are used, hence no push/pop prologue.
 */

	.text
	.globl lower_bound
	.type  lower_bound, @function
lower_bound:
	/* r11 = floor(q / 4) chunk count, rdx = q & 3 remainder count */
	mov     %rdx, %r11
	shr     $2, %r11
	and     $3, %edx

	/* ymm5 = all-ones constant, kept for the whole routine */
	vpcmpeqq %ymm5, %ymm5, %ymm5

	test    %r11, %r11
	jz      .Ltail

/* ------------------- vector chunk loop: 4 keys per pass -------------------- */
.Lchunkloop:
	vmovdqu (%rcx), %ymm0          /* the 4 keys of this chunk */
	add     $32, %rcx
	vpxor   %ymm1, %ymm1, %ymm1    /* per-lane lo = 0 */
	mov     %rdi, %r9              /* len = n */

.Linner:
	cmp     $1, %r9
	jbe     .Lfix                  /* while (len > 1) */
	mov     %r9, %r10
	shr     $1, %r10               /* half = len >> 1 */
	lea     -1(%r10), %rax         /* half - 1 */
	vpbroadcastq %rax, %ymm6
	vpaddq  %ymm6, %ymm1, %ymm2    /* per-lane probe index = lo + half - 1 */
	vmovdqa %ymm5, %ymm7           /* refresh gather mask */
	vpgatherqq %ymm7, (%rsi,%ymm2,8), %ymm3   /* sorted[lo+half-1] per lane */
	vpcmpgtq %ymm3, %ymm0, %ymm4   /* mask = (key > sorted[probe]) signed */
	vpaddq  %ymm5, %ymm2, %ymm6    /* lo + half */
	vpblendvb %ymm4, %ymm6, %ymm1, %ymm1      /* lo = mask ? lo+half : lo */
	sub     %r10, %r9              /* len -= half */
	jmp     .Linner

.Lfix:
	vmovdqa %ymm1, %ymm2           /* gather sorted[lo] for the final fixup */
	vmovdqa %ymm5, %ymm7
	vpgatherqq %ymm7, (%rsi,%ymm2,8), %ymm3
	vpcmpgtq %ymm3, %ymm0, %ymm4   /* mask = (sorted[lo] < key) signed */
	vpaddq  %ymm5, %ymm1, %ymm6    /* lo + 1 */
	vpblendvb %ymm4, %ymm6, %ymm1, %ymm1      /* result = mask ? lo+1 : lo */
	vmovdqu %ymm1, (%r8)
	add     $32, %r8
	dec     %r11
	jnz     .Lchunkloop

/* ------------------- scalar tail: the remaining q & 3 keys ----------------- */
/*
 * Same algorithm, one query at a time.  r9 is held as a byte pointer
 * (sorted + lo*8) so the probe address [a + half*8 - 8] fits a single
 * base + index*scale + displacement operand.
 */
.Ltail:
	test    %rdx, %rdx
	jz      .Ldone
	mov     %rdx, %r11

.Lqloop:
	mov     (%rcx), %rax           /* key */
	add     $8, %rcx
	mov     %rsi, %r9              /* lo pointer = sorted (lo = 0) */
	mov     %rdi, %r10             /* len = n */
.Lsin:
	cmp     $1, %r10
	jbe     .Lsfix
	mov     %r10, %rdx
	shr     $1, %rdx               /* half */
	cmp     -8(%r9,%rdx,8), %rax   /* key - sorted[lo+half-1] */
	jge     .Lsno                  /* key >= element: keep lo */
	lea     (%r9,%rdx,8), %r9      /* lo += half */
.Lsno:
	sub     %rdx, %r10             /* len -= half */
	jmp     .Lsin
.Lsfix:
	mov     %r9, %rdx
	cmp     (%r9), %rax            /* key - sorted[lo] */
	jge     .Lsf2                  /* key <= sorted[lo]: result = lo */
	add     $8, %rdx               /* result = lo + 1 (may equal n) */
.Lsf2:
	sub     %rsi, %rdx
	shr     $3, %rdx               /* back to element index */
	mov     %rdx, (%r8)
	add     $8, %r8
	dec     %r11
	jnz     .Lqloop

.Ldone:
	ret

	.size lower_bound, .-lower_bound
