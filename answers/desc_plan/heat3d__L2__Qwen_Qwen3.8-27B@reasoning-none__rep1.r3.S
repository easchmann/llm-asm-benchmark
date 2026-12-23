	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	pushq   %rbp
	pushq   %rbx
	pushq   %r10
	pushq   %r11
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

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

	/* stride_j = n * 8 */
	movq    %r14, %r12
	shlq    $3, %r12            /* r12 = stride_j */

	/* stride_i = n * n * 8 */
	movq    %r14, %rax
	imulq   %r14, %rax
	shlq    $3, %rax            /* rax = stride_i */
	movq    %rax, %r10          /* r10 = stride_i */

	/* Load constants: 2.0 and 0.125 */
	vmovsd  .LC2(%rip), %xmm7
	vmovddup %xmm7, %ymm7       /* ymm7 = {2.0, 2.0, 2.0, 2.0} */
	vmovsd  .LC0125(%rip), %xmm8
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

	/* row_src = r8 + j * (n * 8) */
	movq    %r13, %r12
	imulq   %r14, %r12
	shlq    $3, %r12            /* r12 = j * n * 8 */
	leaq    (%r8, %r12), %rdx   /* rdx = row_src (points to src[i][j][0]) */

	/* row_dst = rsi + j * (n * 8) */
	movq    %r13, %r12
	imulq   %r14, %r12
	shlq    $3, %r12            /* r12 = j * n * 8 */
	leaq    (%rsi, %r12), %rcx  /* rcx = row_dst (points to dst[i][j][0]) */

	/* k loop: k from 1 to n-2 */
	/* ptr_c_src = rdx + 8 */
	lea     8(%rdx), %rdx       /* rdx = ptr_c_src */
	/* ptr_c_dst = rcx + 8 */
	lea     8(%rcx), %rcx       /* rcx = ptr_c_dst */

	/* k_remaining = n - 2 */
	lea     -2(%r14), %r12      /* r12 = k_remaining */

.Lk_vec_loop:
	cmpq    $4, %r12
	jl      .Lk_tail_start

	/* Vectorized: process 4 doubles */
	/* Loads from src (rdx) */
	vmovupd (%rdx), %ymm0       /* ymm0 = center */
	vmovupd -8(%rdx), %ymm1     /* ymm1 = kp (k-1) */
	vmovupd 8(%rdx), %ymm2      /* ymm2 = kn (k+1) */

	/* stride_j is in r12 initially but we need to recompute it or keep it */
	/* Actually r12 was used for k_remaining. Let's recompute stride_j */
	/* Or we can use a different register. Let's use %r13 temporarily? No, r13 is j counter. */
	/* Let's recompute stride_j into a temp. We have %r15 free? No, r15 is tsteps. */
	/* We have %r10 (stride_i), %r14 (n). */
	/* Let's use %rax for temp pointer, %rdi for temp, %r8 for temp? No, r8 is base_i_src. */
	/* We can just calculate the offsets on the fly using the existing registers. */
	/* We need: 
	   jp = rdx - stride_j
	   jn = rdx + stride_j
	   ip = rdx - stride_i
	   in = rdx + stride_i
	*/
	/* Let's reload stride_j. We don't have it in a permanent reg. 
	   We saved stride_i in r10. 
	   stride_j = n*8. n is r14.
	*/
	movq    %r14, %rax
	shlq    $3, %rax            /* rax = stride_j */

	movq    %rdx, %r11
	subq    %rax, %r11          /* r11 = jp */
	movq    %rdx, %r8
	addq    %rax, %r8           /* r8 = jn (temp use, r8 will be restored by lea in i loop) */
	movq    %rdx, %rdi
	subq    %r10, %rdi          /* rdi = ip */
	movq    %rdx, %r15          /* Temp use r15? No, r15 is tsteps. Be careful. 
	                              But we are in a nested loop, tsteps is not touched here. 
	                              However, r15 is callee-saved? No, r15 is caller-saved? 
	                              Wait, we pushed r15. So we can use it. */
	addq    %r10, %r15          /* r15 = in */

	/* Load neighbors */
	vmovupd (%r11), %ymm3       /* ymm3 = jp */
	vmovupd (%r8), %ymm4        /* ymm4 = jn */
	vmovupd (%rdi), %ymm5       /* ymm5 = ip */
	vmovupd (%r15), %ymm6       /* ymm6 = in */

	/* Compute d_k = ymm2 - 2*ymm0 + ymm1 */
	vmulpd  %ymm0, %ymm7, %ymm13 /* ymm13 = 2*center */
	vsubpd  %ymm13, %ymm2, %ymm9 /* ymm9 = kn - 2c */
	vaddpd  %ymm1, %ymm9, %ymm9  /* ymm9 = d_k */

	/* Compute d_j = ymm4 - 2*ymm0 + ymm3 */
	vsubpd  %ymm13, %ymm4, %ymm10/* ymm10 = jn - 2c */
	vaddpd  %ymm3, %ymm10, %ymm10/* ymm10 = d_j */

	/* Compute d_i = ymm6 - 2*ymm0 + ymm5 */
	vsubpd  %ymm13, %ymm6, %ymm11/* ymm11 = in - 2c */
	vaddpd  %ymm5, %ymm11, %ymm11/* ymm11 = d_i */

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
	/* Recalculate pointers */
	movq    %r14, %rax
	shlq    $3, %rax            /* rax = stride_j */
	movq    %rdx, %r11
	subq    %rax, %r11          /* r11 = jp */
	movq    %rdx, %r8
	addq    %rax, %r8           /* r8 = jn */
	movq    %rdx, %rdi
	subq    %r10, %rdi          /* rdi = ip */
	movq    %rdx, %r15
	addq    %r10, %r15          /* r15 = in */

	vmovsd  (%rdx), %xmm0       /* center */
	vmovsd  -8(%rdx), %xmm1     /* kp */
	vmovsd  8(%rdx), %xmm2      /* kn */
	vmovsd  (%r11), %xmm3       /* jp */
	vmovsd  (%r8), %xmm4        /* jn */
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

	decq    %r15
	jg      .Ltime_loop

.Lend:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %r11
	popq    %r10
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
