.globl lower_bound
.text

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * rdi = n
 * rsi = sorted
 * rdx = q
 * rcx = keys
 * r8 = idx
 */
lower_bound:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	/* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
	mov %rdi, %r12        /* r12 = n */
	mov %rsi, %r13        /* r13 = sorted */
	mov %rdx, %r14        /* r14 = q */
	mov %rcx, %r15        /* r15 = keys */
	mov %r8, %rbx         /* rbx = idx */
	
	xor %r9, %r9          /* r9 = t (query index) */
	
.Lquery_loop:
	cmp %r14, %r9
	jge .Ldone
	
	/* Load current key */
	mov (%r15, %r9, 8), %r10  /* r10 = keys[t] */
	
	/* Binary search: find lower_bound of keys[t] in sorted[0..n-1] */
	xor %rax, %rax        /* rax = left = 0 */
	mov %r12, %rcx        /* rcx = right = n */
	
.Lbinary_search:
	cmp %rcx, %rax
	jge .Lbs_done
	
	/* mid = (left + right) / 2 */
	mov %rax, %r11
	add %rcx, %r11
	shr $1, %r11          /* r11 = mid */
	
	/* Compare sorted[mid] with keys[t] */
	mov (%r13, %r11, 8), %r8  /* r8 = sorted[mid] */
	
	cmp %r10, %r8
	jl .Lbs_left           /* if sorted[mid] < keys[t], search right */
	
	/* sorted[mid] >= keys[t], search left */
	mov %r11, %rcx        /* right = mid */
	jmp .Lbinary_search
	
.Lbs_left:
	/* sorted[mid] < keys[t], search right */
	lea 1(%r11), %rax     /* left = mid + 1 */
	jmp .Lbinary_search
	
.Lbs_done:
	/* rax contains the lower_bound index */
	mov %rax, (%rbx, %r9, 8)  /* idx[t] = rax */
	
	inc %r9
	jmp .Lquery_loop
	
.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
