/* heat3d: explicit 3-D heat equation, tsteps of A->B then B->A
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Uses AVX (256-bit, 4 doubles per vector) + SSE2.
 * Memory layout: A and B are n x n x n, last index fastest.
 * Element (i,j,k) at flat index (i*n + j)*n + k.
 * Only interior elements (1 <= i,j,k <= n-2) are written.
 * Each tstep: B = A + 0.125*(Di A + Dj A + Dk A), then A = B + 0.125*(Di B + Dj B + Dk B).
 */

	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	/* 7 pushes: rsp was 8 mod 16 on entry, now 8+56=64 mod 16 = 0. 16-aligned. */

	/* Save arguments into dedicated registers */
	movq    %rdi, %r15          /* r15 = tsteps remaining */
	movq    %rsi, %r14          /* r14 = n */
	movq    %rdx, %rbx          /* rbx = base_A */
	movq    %rcx, %r11          /* r11 = base_B */

	/* Quick exit: tsteps <= 0 or n < 3 */
	cmpq    $0, %r15
	jle     .Lend
	cmpq    $3, %r14
	jl      .Lend

	/* n_int = n - 2 */
	lea     -2(%r14), %r13      /* r13 = n - 2 (interior count per axis) */

	/* stride_j = n * 8 */
	movq    %r14, %r12
	shlq    $3, %r12            /* r12 = stride_j */

	/* stride_i = n * n * 8 */
	movq    %r14, %rax
	imulq   %r14, %rax
	shlq    $3, %rax            /* rax = stride_i */
	movq    %rax, %r10          /* r10 = stride_i (callee-saved, already pushed) */

	/* Load constants: 2.0 and 0.125 */
	movsd   .LC2(%rip), %xmm7
	vmovddup %xmm7, %ymm7       /* ymm7 = {2.0, 2.0, 2.0, 2.0} */
	movsd   .LC0125(%rip), %xmm8
	vmovddup %xmm8, %ymm8       /* ymm8 = {0.125, 0.125, 0.125, 0.125} */

	/* ---- Outer time-step loop ---- */
.Ltime_loop:

	/* ============ Pass 1: B = f(A) ============ */
	/* Read from rbx (base_A), write to r11 (base_B) */
	movq    %rbx, %rax          /* src_base = A */
	movq    %r11, %rcx          /* dst_base = B */
	jmp     .Lpass_start

.Lpass1_done:
	/* ============ Pass 2: A = f(B) ============ */
	/* Read from r11 (base_B), write to rbx (base_A) */
	movq    %r11, %rax          /* src_base = B */
	movq    %rbx, %rcx          /* dst_base = A */

.Lpass_start:
	/* rax = src_base, rcx = dst_base */
	/* i loop: i = 1 to n-2 */
	movq    $1, %r9             /* r9 = i */
.Li_loop:

	/* base_i_src = rax + i * stride_i */
	movq    %r9, %r12
	imulq   %r10, %r12          /* r12 = i * stride_i */
	leaq    (%rax, %r12), %r8   /* r8 = base_i_src */

	/* base_i_dst = rcx + i * stride_i */
	movq    %r9, %r12
	imulq   %r10, %r12          /* r12 = i * stride_i */
	leaq    (%rcx, %r12), %rsi  /* rsi = base_i_dst */

	/* j loop: j = 1 to n-2 */
	movq    $1, %r13            /* r13 = j */
.Lj_loop:

	/* row_src = r8 + j * stride_j */
	movq    %r13, %r12
	imulq   %r12, %r12, %r12    /* need stride_j... wait */
	/* stride_j is n*8. Recompute or keep. Let's use r12 as temp and recompute stride_j when needed. */
	/* Actually let's precompute stride_j into a register we can use.
	   We have r12 free here (was used for i*stride_i). 
	   But we need stride_j = n*8. n is r14.
	   Let's just compute row addresses using imul with a known value.
	   stride_j = r14 * 8. We can't easily imul by a register without clobbering.
	   Let's store stride_j in %r10? No, r10 = stride_i.
	   Let's just compute: row_src = r8 + (j * n * 8) = r8 + j * stride_j.
	   We'll compute tmp = j, then tmp *= stride_j.
	   stride_j is not in a dedicated reg right now. Let's reload it.
	   Actually, r12 was clobbered. Let's just use a fresh computation.
	   We can do: lea with scale? No, stride_j is not a power of 2 necessarily (well, it's n*8, so it's a multiple of 8, but n is variable).
	   So we must use imul.
	   Let's put stride_j back into a register. We can use %r15? No, r15 = tsteps.
	   We can use %r10? No.
	   Let's just recompute stride_j each time? That's expensive.
	   Better: keep stride_j in a callee-saved register that we haven't used for other long-term things.
	   We used r12 for stride_j initially. Then clobbered it.
	   Let's re-store stride_j into r12 at the start of the j-loop? No, r12 is temp.
	   How about we keep stride_j in %rsi? No, rsi is base_i_dst.
	   Okay, let's just compute it inline.
	   row_src = r8 + j * stride_j
	   We can compute: mov j, %r12; imul %r12, %r14, %r12; shl %r12, $3.
	   That's 3 instructions. Acceptable.
	*/
	/* row_src = r8 + j * (n * 8) */
	movq    %r13, %r12
	imulq   %r14, %r12
	shlq    $3, %r12            /* r12 = j * n * 8 */
	leaq    (%r8, %r12), %rdx   /* rdx = row_src (points to src[i][j][0]) */

	/* row_dst = rsi + j * stride_j */
	movq    %r13, %r12
	imulq   %r14, %r12
	shlq    $3, %r12            /* r12 = j * n * 8 */
	leaq    (%rsi, %r12), %rcx  /* rcx = row_dst (points to dst[i][j][0]) */
	/* Wait, rcx was dst_base. Now it's row_dst. That's fine, we don't need dst_base anymore in this j-iteration. */

	/* k loop: k from 1 to n-2 */
	/* ptr_c_src = rdx + 8 */
	lea     8(%rdx), %rdx       /* rdx = ptr_c_src */
	/* ptr_c_dst = rcx + 8 */
	lea     8(%rcx), %rcx       /* rcx = ptr_c_dst */

	/* k_remaining = n - 2 */
	movq    %r13, %r12          /* r12 = k_remaining (reuse r13? no, r13=j. Use r12) */
	/* Wait, r13 = n-2 was computed earlier. Let's use that. */
	/* Actually r13 was set to j=1 at start of j-loop. We overwrote it.
	   We need n-2. We have n in r14. n-2 = r14 - 2.
	   Let's just use r14 - 2 directly or store it.
	   We stored n-2 in r13 at the very beginning, but then used r13 for j.
	   Let's recompute: k_rem = r14 - 2.
	*/
	lea     -2(%r14), %r12      /* r12 = k_remaining */

.Lk_vec_loop:
	cmpq    $4, %r12
	jl      .Lk_tail_start

	/* Vectorized: process 4 doubles */
	/* Loads from src (rdx) */
	vmovupd (%rdx), %ymm0       /* ymm0 = center */
	vmovupd -8(%rdx), %ymm1     /* ymm1 = kp (k-1) */
	vmovupd 8(%rdx), %ymm2      /* ymm2 = kn (k+1) */

	/* jp = rdx - stride_j */
	/* stride_j = n*8. Compute it. */
	movq    %r14, %r15          /* temp n */
	shlq    $3, %r15            /* r15 = stride_j */
	subq    %r15, %rax          /* rax = jp? No, rax is src_base. Use r10? No, r10=stride_i. Use r8? r8=base_i_src. */
	/* We need a temp register for the pointer. */
	/* Let's use %r10 as temp? No, r10 is stride_i (callee-saved, but we can clobber if we restore? No, we don't restore in loop. */
	/* Better: compute the address in a register that is not used for other persistent things.
	   We have %r10 (stride_i), %r11 (base_B, not used in pass), %r12 (k_rem), %r13 (j), %r14 (n), %r15 (tsteps).
	   Wait, in this pass, we are reading from rax (src_base) and writing to rcx (dst).
	   base_i_src is in r8. base_i_dst is in rsi.
	   stride_i is in r10.
	   We need jp, jn, ip, in.
	   Let's use %r10 for stride_i (permanent), and compute pointers in temp regs.
	   Temp regs available: %rdi, %r10 (if we clobber and reload? no), %r15 (if we clobber? no).
	   Let's use %rdi, %r10, %r15? No.
	   How about we just compute the lea with an immediate offset if possible? No, stride is runtime.
	   Let's use %rax, %rdi, %r10, %r15 as temps for pointers, and reload stride_i from memory? No.
	   Let's keep stride_i in %r10.
	   For jp: we can do: lea -stride_j(%rdx), %reg.
	   Let's use %r15 as temp for stride_j, then use %r10, %r11, %rdi, %rax for pointers?
	   r11 is base_B (not used in this pass, pass 1 reads from A). So r11 is free.
	   rax is src_base. We can clobber it if we don't need it. We don't need src_base after computing row_src.
	   So:
	   r11 = jp
	   rax = jn
	   rdi = ip
	   r10 = in  (clobber stride_i!)
	   But we need stride_i for ip/in.
	   So:
	   1. Compute stride_j in r15.
	   2. jp = rdx - r15 -> store in r11.
	   3. jn = rdx + r15 -> store in rax.
	   4. ip = rdx - r10 -> store in rdi.
	   5. in = rdx + r10 -> store in r10? No, r10 is stride_i.
	   We need 4 pointers. We have r11, rax, rdi, and... r15? r15 holds stride_j.
	   Let's reload stride_i into r10? It's already there.
	   Let's use:
	   r11 = jp
	   rax = jn
	   rdi = ip
	   r15 = in (clobber stride_j, which is fine since we're done with it for this iteration)
	*/
	/* stride_j = n*8 */
	movq    %r14, %r15
	shlq    $3, %r15            /* r15 = stride_j */

	/* jp = rdx - r15 */
	movq    %rdx, %r11
	subq    %r15, %r11          /* r11 = jp */

	/* jn = rdx + r15 */
	movq    %rdx, %rax
	addq    %r15, %rax          /* rax = jn */

	/* ip = rdx - r10 */
	movq    %rdx, %rdi
	subq    %r10, %rdi          /* rdi = ip */

	/* in = rdx + r10 */
	movq    %rdx, %r15
	addq    %r10, %r15          /* r15 = in */

	/* Load neighbors */
	vmovupd (%r11), %ymm3       /* ymm3 = jp */
	vmovupd (%rax), %ymm4       /* ymm4 = jn */
	vmovupd (%rdi), %ymm5       /* ymm5 = ip */
	vmovupd (%r15), %ymm6       /* ymm6 = in */

	/* Compute d_k = ymm2 - 2*ymm0 + ymm1 */
	vmulpd  %ymm0, %ymm7, %ymm9  /* ymm9 = 2*center */
	vsubpd  %ymm9, %ymm2, %ymm9  /* ymm9 = kn - 2c */
	vaddpd  %ymm1, %ymm9, %ymm9  /* ymm9 = d_k */

	/* Compute d_j = ymm4 - 2*ymm0 + ymm3 */
	vsubpd  %ymm9, %ymm4, %ymm10 /* ymm10 = jn - 2c? No, ymm9 is d_k, not 2c. */
	/* We need 2c again. Let's reuse ymm9? No, we need d_k for the sum.
	   Let's compute 2c in ymm10, then use it for d_j and d_i.
	   But we already computed d_k.
	   Let's redo:
	   ymm10 = 2*center
	   d_k = ymm2 - ymm10 + ymm1
	   d_j = ymm4 - ymm10 + ymm3
	   d_i = ymm6 - ymm10 + ymm5
	*/
	vmulpd  %ymm0, %ymm7, %ymm10 /* ymm10 = 2c */
	vsubpd  %ymm10, %ymm2, %ymm9 /* ymm9 = kn - 2c */
	vaddpd  %ymm1, %ymm9, %ymm9  /* ymm9 = d_k */

	vsubpd  %ymm10, %ymm4, %ymm10/* ymm10 = jn - 2c */
	vaddpd  %ymm3, %ymm10, %ymm10/* ymm10 = d_j */

	vsubpd  %ymm10, %ymm6, %ymm11/* ymm11 = in - 2c (using ymm10 as 2c? No, ymm10 is d_j now) */
	/* Oops. Let's use a dedicated register for 2c.
	   Let's use ymm13 for 2c.
	*/
	vmulpd  %ymm0, %ymm7, %ymm13 /* ymm13 = 2c */
	vsubpd  %ymm13, %ymm2, %ymm9 /* ymm9 = d_k */
	vaddpd  %ymm1, %ymm9, %ymm9
	vsubpd  %ymm13, %ymm4, %ymm10/* ymm10 = d_j */
	vaddpd  %ymm3, %ymm10, %ymm10
	vsubpd  %ymm13, %ymm6, %ymm11/* ymm11 = d_i */
	vaddpd  %ymm5, %ymm11, %ymm11

	/* Sum = d_k + d_j + d_i */
	vaddpd  %ymm9, %ymm10, %ymm14
	vaddpd  %ymm11, %ymm14, %ymm14

	/* Result = center + 0.125 * sum */
	vmulpd  %ymm8, %ymm14, %ymm14
	vaddpd  %ymm0, %ymm14, %ymm14

	/* Store to dst */
	vmovupd %ymm14, (%rcx)

	/* Advance pointers */
	addq    $32, %rdx           /* ptr_c_src += 4 doubles */
	addq    $32, %rcx           /* ptr_c_dst += 4 doubles */
	subq    $4, %r12            /* k_rem -= 4 */
	jmp     .Lk_vec_loop

.Lk_tail_start:
	/* Scalar tail: k_rem in [1, 3] */
.Lk_tail:
	cmpq    $0, %r12
	je      .Lk_done

	/* Load scalar values */
	movq    %r14, %r15
	shlq    $3, %r15            /* r15 = stride_j */
	movq    %rdx, %r11
	subq    %r15, %r11          /* r11 = jp */
	movq    %rdx, %rax
	addq    %r15, %rax          /* rax = jn */
	movq    %rdx, %rdi
	subq    %r10, %rdi          /* rdi = ip */
	movq    %rdx, %r15
	addq    %r10, %r15          /* r15 = in */

	vmovsd  (%rdx), %xmm0       /* center */
	vmovsd  -8(%rdx), %xmm1     /* kp */
	vmovsd  8(%rdx), %xmm2      /* kn */
	vmovsd  (%r11), %xmm3       /* jp */
	vmovsd  (%rax), %xmm4       /* jn */
	vmovsd  (%rdi), %xmm5       /* ip */
	vmovsd  (%r15), %xmm6       /* in */

	/* Compute */
	vmulsd  %xmm0, %xmm7, %xmm13/* xmm13 = 2c */
	vsubsd  %xmm13, %xmm2, %xmm9/* xmm9 = kn - 2c */
	vaddsd  %xmm1, %xmm9, %xmm9 /* xmm9 = d_k */
	vsubsd  %xmm13, %xmm4, %xmm10/* xmm10 = jn - 2c */
	vaddsd  %xmm3, %xmm10, %xmm10/* xmm10 = d_j */
	vsubsd  %xmm13, %xmm6, %xmm11/* xmm11 = in - 2c */
	vaddsd  %xmm5, %xmm11, %xmm11/* xmm11 = d_i */

	vaddsd  %xmm9, %xmm10, %xmm14
	vaddsd  %xmm11, %xmm14, %xmm14

	vmulsd  %xmm8, %xmm14, %xmm14
	vaddsd  %xmm0, %xmm14, %xmm14

	vmovsd  %xmm14, (%rcx)

	addq    $8, %rdx
	addq    $8, %rcx
	decq    %r12
	jmp     .Lk_tail

.Lk_done:
	/* End of k loop for this j */
	incq    %r13
	cmpq    %r14, %r13          /* j < n? i.e., j <= n-2? */
	ja      .Li_next            /* if j > n-2, done with j loop */
	/* Wait, j goes 1 to n-2. So j <= n-2. */
	/* n-2 = r14-2. */
	/* Compare j with n-2. */
	lea     -2(%r14), %r12
	cmpq    %r12, %r13
	jle     .Lj_loop
	/* if j > n-2, exit j loop */
	jmp     .Li_next

.Li_next:
	incq    %r9
	lea     -2(%r14), %r12
	cmpq    %r12, %r9
	jle     .Li_loop
	/* if i > n-2, exit i loop */
	jmp     .Lpass1_done

.Lend:
	vzeroupper
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .rodata
	.align 8
.LC2:
	.long   0x00000000
	.long   0x40000000      /* 2.0 */
.LC0125:
	.long   0x00000000
	.long   0x3F300000      /* 0.125 */

	.size heat3d, .-heat3d
