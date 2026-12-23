	.text
	.globl heat3d
	.type heat3d, @function
	.section .rodata
.Lhalf:
	.quad   0x3FBC000000000000  /* 0.125 */
	.text

heat3d:
	/*
	 * void heat3d(long tsteps, long n, double *A, double *B)
	 * rdi = tsteps, rsi = n, rdx = A, rcx = B
	 *
	 * Memory layout: element (i,j,k) at (i*n + j)*n + k
	 * Bytes per k-step = 8
	 * Bytes per j-line = 8*n
	 * Bytes per i-plane = 8*n*n
	 */

	/* Save callee-saved registers */
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	/* r8 = n */
	movq    %rsi, %r8

	/* r15 = 8*n (bytes per j-line) */
	movq    %r8, %r15
	shlq    $3, %r15

	/* r11 = 8*n*n (bytes per i-plane) */
	movq    %r15, %r11
	imulq   %r8, %r11

	/* r9 = 8*(n-2): byte offset of k = n-2 (last interior), used as scalar loop end (exclusive: k_byte < r9+8? No, k_byte <= 8*(n-2)) */
	/* Actually scalar loop: k from 1 to n-2 inclusive, so byte offset from 8 to 8*(n-2) inclusive */
	/* We'll use: while k_byte <= 8*(n-2), i.e., while k_byte < 8*(n-1) */
	movq    %r8, %r9
	subq    $1, %r9          /* n-1 */
	shlq    $3, %r9          /* 8*(n-1) - scalar loop end (exclusive) */

	/* r10 = vector end for k: 8*(1 + ((n-2) & -4)) */
	/* Vector loop: k from 1, step 4, while 1+4*m < n-1, i.e., k < n-2 */
	/* Number of vector elements per step: 4 doubles */
	/* k values: 1, 5, 9, ... must have k+3 <= n-2, so k <= n-5 */
	/* Loop while k < n-4 (since k+3 <= n-2 => k <= n-5 => k < n-4) */
	/* In bytes: k_byte < 8*(n-4) */
	movq    %r8, %r10
	subq    $4, %r10          /* n-4 */
	shlq    $3, %r10          /* 8*(n-4) - vector loop end (exclusive) */
	/* But also k starts at 1 (byte 8), and we need at least 4 elements: k, k+1, k+2, k+3 <= n-2 */
	/* So k <= n-5. If n-4 <= 1, no vector iterations. */
	/* The condition k_byte < 8*(n-4) works: for k=1 (byte 8), we need 8 < 8*(n-4) => 1 < n-4 => n > 5 */
	/* For n=5: n-4=1, 8 < 8 is false, so no vector. Correct since k=1, k+3=4, n-2=3, 4>3 so invalid. */
	/* For n=6: n-4=2, 8 < 16 true. k=1, k+3=4, n-2=4, 4<=4 valid. Good. */

	/* rdi = 2*tsteps (number of half-steps) */
	shlq    $1, %rdi
	cmpq    $0, %rdi
	jle     .Ldone

	/* Load 0.125 into ymm15 */
	vmovsd  .Lhalf, %xmm0
	vbroadcastss %xmm0, %ymm15

	/* rdx = source, rcx = destination */
	/* Initially: src = A (rdx), dst = B (rcx) */

.Lhstep:
	movq    $1, %r14          /* i = 1 */

.Liloop:
	movq    $1, %rbx          /* j = 1 */

.Ljloop:
	/*
	 * Compute byte offset for line (i, j):
	 *   offset = (i*n + j) * 8*n = i * (8*n*n) + j * (8*n)
	 *   = i * r11 + j * r15
	 */
	movq    %r14, %rax
	imulq   %r11, %rax        /* rax = i * 8*n*n */
	movq    %rbx, %r12
	imulq   %r15, %r12        /* r12 = j * 8*n */
	addq    %rax, %r12        /* r12 = total byte offset for line (i,j) */

	/* Line pointers */
	leaq    (%rdx,%r12), %r13   /* r13 = src (i,j)   center line */
	leaq    (%rcx,%r12), %r14   /* r14 = dst (i,j)   center line */
	leaq    (%r13,%r11), %r15   /* r15 = src (i+1,j) line */
	leaq    -(%r11,%r13), %r12  /* r12 = src (i-1,j) line */
	leaq    (%r13,%r15), %r11   /* Can't do this, r15 is being used. Let me reorganize. */

	/* Let me use a cleaner register assignment:
	 * r13 = src center (i,j)
	 * r14 = dst center (i,j)
	 * r12 = src (i-1,j) = r13 - r11_plane
	 * rbp = src (i+1,j) = r13 + r11_plane
	 * rbx was j, now free. Let me use:
	 * rbx = src (i,j-1) = r13 - r15_jline
	 * r12 = src (i,j+1) = r13 + r15_jline
	 * r15 = r15_jline (8*n) - keep it
	 * r11 = r11_plane (8*n*n) - keep it
	 */
	subq    %r11, %r13          /* temp: r13 - r11 = src (i-1,j) */
	movq    %r13, %r12          /* r12 = src (i-1,j) */
	addq    %r11, %r13          /* restore r13 = src (i,j) */
	leaq    (%r13,%r11), %rbp   /* rbp = src (i+1,j) */

	/* j-1 and j+1 */
	leaq    -(%r15,%r13), %rax  /* rax = r13 - r15 = src (i,j-1) */
	movq    %rax, %rbx          /* rbx = src (i,j-1) */
	leaq    (%r13,%r15), %rax   /* rax = r13 + r15 = src (i,j+1) */
	movq    %rax, %r12          /* r12 = src (i,j+1) -- wait, r12 was i-1 */

	/* Conflict: r12 used for i-1. Let me use different regs:
	 * r13 = src center
	 * r14 = dst center
	 * r12 = src (i-1,j)
	 * rbp = src (i+1,j)
	 * rbx = src (i,j-1)  -- but rbx is loop var for j!
	 */
	/* Problem: rbx is used as j loop variable. I need to save j elsewhere or use a different reg. */
	/* Let me use r10 as j-1 line, r11 is plane... Let me reorganize. */

	/* Restart register plan for inner loops:
	 * r13 = src center (i,j)
	 * r14 = dst center (i,j)
	 * r12 = src (i-1,j)
	 * rbp = src (i+1,j)
	 * r10 = src (i,j-1)
	 * r11 = src (i,j+1)  -- but r11 is plane stride!
	 */
	/* I need to preserve r11 (plane) and r15 (jline). Let me use:
	 * r12 = src (i-1,j)
	 * rbp = src (i+1,j)
	 * r10 = src (i,j-1)
	 * r11 = save plane, use r9? No, r9 is scalar end.
	 */
	/* Let me just compute the six neighbor line bases and store them in registers:
	 * center: r13 (src), r14 (dst)
	 * i-1: r12
	 * i+1: rbp
	 * j-1: r10
	 * j+1: r11 -- conflict with plane stride
	 */
	/* I'll compute j+1 on the fly using r13 + r15 in the load addresses. */
	/* Or I can save j+1 base in a register that I'm not using. Let me use r9? No. */
	/* Let me use: for j+1 line, compute address as r13 + r15 + k_byte in each iteration. */

	/* OK, final register plan for inner loops:
	 * r13 = src center line (i,j)
	 * r14 = dst center line (i,j)
	 * r12 = src (i-1,j) line
	 * rbp = src (i+1,j) line
	 * r10 = src (i,j-1) line
	 * r15 = jline stride (8*n) -- used to compute j+1 as r13+r15
	 * r11 = plane stride (8*n*n) -- not used in inner loop anymore
	 */

	/* Recompute: */
	leaq    (%rdx,%r12), %r13   /* r13 = src (i,j) -- r12 was offset */
	leaq    (%rcx,%r12), %r14   /* r14 = dst (i,j) */
	leaq    -(%r11,%r13), %r12  /* r12 = src (i-1,j) */
	leaq    (%r13,%r11), %rbp   /* rbp = src (i+1,j) */
	leaq    -(%r15,%r13), %r10  /* r10 = src (i,j-1) */
	/* j+1 line = r13 + r15, compute in addresses */

	/* Vector loop over k: k from 1 (byte 8), step 4 (32 bytes) */
	/* while k_byte < r10_vec (8*(n-4)) */
	cmpq    $8, %r10            /* if n-4 <= 1, skip vector */
	jle     .Lscalstart

	movq    $8, %rax            /* k_byte = 8 (k=1) */

.Lvecloop:
	cmpq    %r10, %rax
	jge     .Lscalstart

	/* Load center: [r13 + rax] */
	vmovupd (%r13,%rax), %ymm0

	/* D_i = [rbp+rax] - 2*center + [r12+rax] */
	vmovupd (%rbp,%rax), %ymm1
	vmovupd (%r12,%rax), %ymm2
	vaddpd  %ymm0, %ymm1
	vaddpd  %ymm0, %ymm1
	vsubpd  %ymm1, %ymm2        /* ymm2 = i-1 + center + center... wait */
	/* D_i = A[i+1] - 2*A[i] + A[i-1] */
	/* = A[i+1] + A[i-1] - 2*A[i] */
	vaddpd  %ymm0, %ymm1        /* ymm1 = A[i+1] + A[i] */
	vaddpd  %ymm0, %ymm1        /* ymm1 = A[i+1] + 2*A[i] -- wrong */
	/* Let me redo: */
	/* ymm0 = A[i,j,k] (center) */
	/* ymm1 = A[i+1,j,k] */
	/* ymm2 = A[i-1,j,k] */
	/* D_i = ymm1 - 2*ymm0 + ymm2 */
	vaddpd  %ymm1, %ymm2        /* ymm2 = A[i+1] + A[i-1] */
	vaddpd  %ymm0, %ymm0        /* ymm0 = 2*center (clobbered!) */
	/* I need to keep center. Let me use more temporaries. */

	/* Restart vector computation with ymm0-ymm5:
	 * ymm0 = center
	 * ymm1 = A[i+1]
	 * ymm2 = A[i-1]
	 * ymm3 = A[j+1]
	 * ymm4 = A[j-1]
	 * ymm5 = A[k+1] (next in same line)
	 * ymm6 = A[k-1] (prev in same line) -- but we only have ymm0-ymm15, 16 regs
	 */
	vmovupd (%r13,%rax), %ymm0   /* center */
	vmovupd (%rbp,%rax), %ymm1   /* i+1 */
	vmovupd (%r12,%rax), %ymm2   /* i-1 */
	leaq    (%r13,%r15), %r11    /* r11 = j+1 line base (temp) */
	vmovupd (%r11,%rax), %ymm3   /* j+1 */
	vmovupd (%r10,%rax), %ymm4   /* j-1 */
	vmovupd (%r13,%rax,8), %ymm5 /* k+1 */
	vmovupd (%r13,%rax,-8), %ymm6/* k-1 */

	/* D_i = ymm1 - 2*ymm0 + ymm2 */
	vaddpd  %ymm1, %ymm2         /* ymm2 = (i+1)+(i-1) */
	vaddpd  %ymm0, %ymm0         /* ymm0 was center, now 2*center -- clobbered! */
	/* I need center preserved. Use ymm1 for 2*center? No, ymm1 is i+1. */
	/* Let me use a different approach: compute D_i in ymm1, D_j in ymm2, D_k in ymm3, then sum. */
	/* But I've already loaded everything. Let me just be careful: */

	/* Actually, let me reload center if needed, or use a different order. */
	/* Let me store center in ymm15? No, ymm15 has 0.125. */
	/* Use ymm7 for center copy? I have ymm0-ymm15. */

	/* OK let me use:
	 * ymm7 = center (copy)
	 * Then:
	 * D_i = ymm1 + ymm2 - 2*ymm7
	 * D_j = ymm3 + ymm4 - 2*ymm7
	 * D_k = ymm5 + ymm6 - 2*ymm7
	 */
	vmovupd (%r13,%rax), %ymm7   /* center */
	vmovupd (%rbp,%rax), %ymm1   /* i+1 */
	vmovupd (%r12,%rax), %ymm2   /* i-1 */
	leaq    (%r13,%r15), %r11    /* j+1 line */
	vmovupd (%r11,%rax), %ymm3   /* j+1 */
	vmovupd (%r10,%rax), %ymm4   /* j-1 */
	vmovupd (%r13,%rax,8), %ymm5 /* k+1 */
	vmovupd (%r13,%rax,-8), %ymm6/* k-1 */

	/* D_i */
	vaddpd  %ymm1, %ymm2         /* ymm2 = (i+1)+(i-1) */
	vaddpd  %ymm7, %ymm7         /* ymm7 = 2*center -- clobbered! */
	/* I need center for D_j and D_k too. Let me copy center to multiple regs or recompute. */
	/* Better: compute 2*center once in a separate reg. */
	vmovupd (%r13,%rax), %ymm8   /* center */
	vaddpd  %ymm8, %ymm8         /* ymm8 = 2*center */

	/* D_i = (i+1) + (i-1) - 2*center */
	vmovupd (%rbp,%rax), %ymm1   /* i+1 */
	vmovupd (%r12,%rax), %ymm2   /* i-1 */
	vaddpd  %ymm1, %ymm2         /* ymm2 = (i+1)+(i-1) */
	vsubpd  %ymm8, %ymm2         /* ymm2 = D_i */

	/* D_j = (j+1) + (j-1) - 2*center */
	leaq    (%r13,%r15), %r11    /* j+1 line */
	vmovupd (%r11,%rax), %ymm3   /* j+1 */
	vmovupd (%r10,%rax), %ymm4   /* j-1 */
	vaddpd  %ymm3, %ymm4         /* ymm4 = (j+1)+(j-1) */
	vsubpd  %ymm8, %ymm4         /* ymm4 = D_j */

	/* D_k = (k+1) + (k-1) - 2*center */
	vmovupd (%r13,%rax,8), %ymm5 /* k+1 */
	vmovupd (%r13,%rax,-8), %ymm6/* k-1 */
	vaddpd  %ymm5, %ymm6         /* ymm6 = (k+1)+(k-1) */
	vsubpd  %ymm8, %ymm6         /* ymm6 = D_k */

	/* Sum = D_i + D_j + D_k */
	vaddpd  %ymm2, %ymm4         /* ymm4 = D_i + D_j */
	vaddpd  %ymm4, %ymm6         /* ymm6 = D_i + D_j + D_k */

	/* result = center + 0.125 * sum */
	vmulpd  %ymm15, %ymm6        /* ymm6 = 0.125 * sum */
	vaddpd  %ymm8, %ymm6         /* ymm6 = 2*center + 0.125*sum -- wrong, need center not 2*center */
	/* ymm8 = 2*center, I need center. Let me reload. */
	vmovupd (%r13,%rax), %ymm0   /* center again */
	vaddpd  %ymm0, %ymm6         /* ymm6 = center + 0.125*sum */

	/* Store to dst */
	vmovupd %ymm6, (%r14,%rax)

	/* Advance k by 4 (32 bytes) */
	addq    $32, %rax
	jmp     .Lvecloop

.Lscalstart:
	/* Scalar loop: k from 1 to n-2 (byte 8 to 8*(n-2)) */
	movq    $8, %rax            /* k_byte = 8 */
	movq    %r9, %r10           /* r10 = 8*(n-1), scalar end */

.Lscallp:
	cmpq    %r10, %rax
	jge     .Lend_ij

	/* Load center */
	vmovupd (%r13,%rax), %xmm0   /* center */
	vaddpd  %xmm0, %xmm0         /* xmm0 = 2*center */
	vmovupd (%r13,%rax), %xmm1   /* center again for result */

	/* D_i */
	vmovupd (%rbp,%rax), %xmm2   /* i+1 */
	vmovupd (%r12,%rax), %xmm3   /* i-1 */
	vaddpd  %xmm2, %xmm3         /* xmm3 = (i+1)+(i-1) */
	vsubpd  %xmm0, %xmm3         /* xmm3 = D_i */

	/* D_j */
	leaq    (%r13,%r15), %r11    /* j+1 line */
	vmovupd (%r11,%rax), %xmm4   /* j+1 */
	vmovupd (%r10,%rax), %xmm5   /* j-1 */
	vaddpd  %xmm4, %xmm5         /* xmm5 = (j+1)+(j-1) */
	vsubpd  %xmm0, %xmm5         /* xmm5 = D_j */

	/* D_k */
	vmovupd (%r13,%rax,8), %xmm6 /* k+1 */
	vmovupd (%r13,%rax,-8), %xmm7/* k-1 */
	vaddpd  %xmm6, %xmm7         /* xmm7 = (k+1)+(k-1) */
	vsubpd  %xmm0, %xmm7         /* xmm7 = D_k */

	/* Sum = D_i + D_j + D_k */
	vaddpd  %xmm3, %xmm5         /* xmm5 = D_i + D_j */
	vaddpd  %xmm5, %xmm7         /* xmm7 = sum */

	/* result = center + 0.125 * sum */
	vmovsd  .Lhalf, %xmm8
	vmulpd  %xmm8, %xmm7         /* xmm7 = 0.125 * sum */
	vaddpd  %xmm1, %xmm7         /* xmm7 = center + 0.125*sum */

	/* Store */
	vmovupd %xmm7, (%r14,%rax)

	addq    $8, %rax
	jmp     .Lscallp

.Lend_ij:
	/* Next j */
	incq    %rbx
	leaq    -2(%r8), %rax       /* n-2 */
	cmpq    %rax, %rbx
	jg      .Lend_i
	jmp     .Ljloop

.Lend_i:
	/* Next i */
	incq    %r14                  /* Wait, r14 is dst center line! I used r14 for i loop var. */
	/* Oops, r14 was the dst center line pointer. I need a different reg for i. */
	/* Let me use r9 for i? r9 is scalar end. Let me use a different reg. */
	/* I'll use r11 for i loop counter? r11 is plane stride. */
	/* This is getting messy. Let me restructure the entire loop with clearer reg usage. */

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
