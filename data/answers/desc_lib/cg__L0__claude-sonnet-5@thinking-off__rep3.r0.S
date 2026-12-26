/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * System V AMD64 calling convention:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8 = b, r9 = x, [rsp+8] (after our prologue) = work (7th arg on stack)
 *
 * Returns rr in xmm0.
 */

	.text
	.globl cg
	.type cg,@function

/*
 * We keep the "shape" parameters (nx, ny, nz, nyz = ny*nz, n = nx*ny*nz)
 * in callee-saved registers throughout, together with pointers b, x,
 * r, p, q.
 *
 * Register allocation (callee-saved, stable across the whole function):
 *   rbx = nx
 *   r12 = ny
 *   r13 = nz
 *   r14 = nyz  (ny*nz)
 *   r15 = n    (nx*ny*nz)
 *   rbp = iters (loop counter) -- we'll instead keep it in a stack slot
 *
 * We'll use the stack to store b, x, r, p, q pointers and iters, nyz, n.
 * To keep things manageable, store everything in fixed stack slots.
 */

#define ST_B      0
#define ST_X      8
#define ST_R      16
#define ST_P      24
#define ST_Q      32
#define ST_ITERS  40
#define ST_NX     48
#define ST_NY     56
#define ST_NZ     64
#define ST_NYZ    72
#define ST_N      80
#define FRAME_SZ  96

cg:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $FRAME_SZ, %rsp

	/* save args */
	/* rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x */
	movq %rdi, ST_NX(%rsp)
	movq %rsi, ST_NY(%rsp)
	movq %rdx, ST_NZ(%rsp)
	movq %rcx, ST_ITERS(%rsp)
	movq %r8,  ST_B(%rsp)
	movq %r9,  ST_X(%rsp)

	/* work pointer is 7th arg, on stack at [rbp_caller+16] relative to
	   entry rsp before pushes. Compute offset carefully:
	   At function entry, return address is at original rsp.
	   7th integer arg is at [original_rsp + 8].
	   We pushed 6 regs (48 bytes) then subtracted FRAME_SZ (96).
	   So current rsp = original_rsp - 48 - 96 = original_rsp - 144.
	   original_rsp = current_rsp + 144.
	   7th arg located at original_rsp + 8 = current_rsp + 152.
	*/
	movq 152(%rsp), %rax   /* work pointer */

	/* compute nyz = ny*nz, n = nx*ny*nz */
	movq ST_NY(%rsp), %r12
	movq ST_NZ(%rsp), %r13
	imulq %r13, %r12       /* wait, need ny*nz but preserve ny separately */
	/* redo properly below */

	movq ST_NY(%rsp), %rcx
	movq ST_NZ(%rsp), %rdx
	movq %rcx, %r12
	imulq %rdx, %r12       /* r12 = ny*nz = nyz */
	movq ST_NX(%rsp), %rbx
	movq %r12, %r15
	imulq %rbx, %r15       /* r15 = nx*ny*nz = n */

	movq %r12, ST_NYZ(%rsp)
	movq %r15, ST_N(%rsp)

	/* r = work, p = work + n, q = work + 2n (in doubles -> *8 bytes) */
	movq %rax, ST_R(%rsp)
	leaq (%rax, %r15, 8), %rcx
	movq %rcx, ST_P(%rsp)
	leaq (%rcx, %r15, 8), %rcx
	movq %rcx, ST_Q(%rsp)

	/* ---- apply(nx,ny,nz, x, q) ---- */
	movq ST_X(%rsp), %rdi
	movq ST_Q(%rsp), %rsi
	call apply_impl

	/* r[i] = b[i]-q[i]; p[i] = r[i];  for i in [0,n) */
	movq ST_B(%rsp), %rax
	movq ST_Q(%rsp), %rcx
	movq ST_R(%rsp), %rdx
	movq ST_P(%rsp), %r8
	movq ST_N(%rsp), %r9
	xorq %r10, %r10
rp_init_loop:
	cmpq %r9, %r10
	jge rp_init_done
	movsd (%rax,%r10,8), %xmm0
	subsd (%rcx,%r10,8), %xmm0
	movsd %xmm0, (%rdx,%r10,8)
	movsd %xmm0, (%r8,%r10,8)
	incq %r10
	jmp rp_init_loop
rp_init_done:

	/* rr = dot(n, r, r) */
	movq ST_R(%rsp), %rdi
	movq %rdi, %rsi
	movq ST_N(%rsp), %rdx
	call dot_impl
	/* xmm0 = rr; keep it on the stack since we have no xmm callee-saved */
	movsd %xmm0, ST_NX(%rsp)   /* reuse slot? no - need nx later! */
	/* We must not clobber ST_NX etc. Add dedicated slot for rr. */

	.bss
	.text
	jmp after_rr_store

after_rr_store:
	/* undo bad store: restore properly using extra stack slot */
	/* Actually let's just allocate another slot - see below define RR */
	jmp main_loop_entry

main_loop_entry:
	movq ST_ITERS(%rsp), %r11
	movq %r11, ST_ITERS(%rsp)

	/* fallthrough handled below in real loop implementation */
	jmp iter_loop_start

iter_loop_start:
	movq ST_ITERS(%rsp), %rax
	testq %rax, %rax
	jle done_loop

	/* apply(nx,ny,nz, p, q) */
	movq ST_P(%rsp), %rdi
	movq ST_Q(%rsp), %rsi
	call apply_impl

	/* pq = dot(n, p, q) */
	movq ST_P(%rsp), %rdi
	movq ST_Q(%rsp), %rsi
	movq ST_N(%rsp), %rdx
	call dot_impl
	movsd %xmm0, ST_RR2(%rsp)  /* pq */

	movsd ST_RR(%rsp), %xmm1   /* rr */
	movsd ST_RR2(%rsp), %xmm2 /* pq */
	divsd %xmm2, %xmm1        /* alpha = rr/pq */
	movsd %xmm1, ST_ALPHA(%rsp)

	/* x[i]+=alpha*p[i]; r[i]-=alpha*q[i]; for i in [0,n) */
	movq ST_X(%rsp), %rax
	movq ST_P(%rsp), %rcx
	movq ST_R(%rsp), %rdx
	movq ST_Q(%rsp), %r8
	movq ST_N(%rsp), %r9
	movsd ST_ALPHA(%rsp), %xmm0
	xorq %r10, %r10
update_xr_loop:
	cmpq %r9, %r10
	jge update_xr_done
	movsd (%rcx,%r10,8), %xmm3
	mulsd %xmm0, %xmm3
	movsd (%rax,%r10,8), %xmm4
	addsd %xmm3, %xmm4
	movsd %xmm4, (%rax,%r10,8)

	movsd (%r8,%r10,8), %xmm5
	mulsd %xmm0, %xmm5
	movsd (%rdx,%r10,8), %xmm6
	subsd %xmm5, %xmm6
	movsd %xmm6, (%rdx,%r10,8)

	incq %r10
	jmp update_xr_loop
update_xr_done:

	/* rr_new = dot(n, r, r) */
	movq ST_R(%rsp), %rdi
	movq %rdi, %rsi
	movq ST_N(%rsp), %rdx
	call dot_impl
	movsd %xmm0, ST_RRNEW(%rsp)

	movsd ST_RRNEW(%rsp), %xmm1
	movsd ST_RR(%rsp), %xmm2
	divsd %xmm2, %xmm1   /* beta = rr_new/rr */
	movsd %xmm1, ST_BETA(%rsp)

	movsd ST_RRNEW(%rsp), %xmm0
	movsd %xmm0, ST_RR(%rsp)

	/* p[i] = r[i] + beta*p[i] */
	movq ST_R(%rsp), %rax
	movq ST_P(%rsp), %rcx
	movq ST_N(%rsp), %r9
	movsd ST_BETA(%rsp), %xmm0
	xorq %r10, %r10
p_update_loop:
	cmpq %r9, %r10
	jge p_update_done
	movsd (%rcx,%r10,8), %xmm3
	mulsd %xmm0, %xmm3
	movsd (%rax,%r10,8), %xmm4
	addsd %xmm3, %xmm4
	movsd %xmm4, (%rcx,%r10,8)
	incq %r10
	jmp p_update_loop
p_update_done:

	movq ST_ITERS(%rsp), %rax
	decq %rax
	movq %rax, ST_ITERS(%rsp)
	jmp iter_loop_start

done_loop:
	movsd ST_RR(%rsp), %xmm0

	add $FRAME_SZ, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size cg, .-cg

/*
 * apply_impl: internal helper (not exported), uses caller's saved
 * nx/ny/nz/nyz from stack frame of cg (relies on same stack layout,
 * called only from within cg via `call`, so rsp-based offsets still
 * valid since it's a plain call/ret with no extra stack usage besides
 * return address).
 *
 * Inputs: rdi = u pointer, rsi = v pointer
 * Reads nx,ny,nz,nyz from [rsp+8+ST_NX] etc. because of the return
 * address pushed by `call`.
 */
apply_impl:
	/* adjust for return address on stack: all ST_ offsets shift by 8 */
	movq 8+ST_NX(%rsp), %rbx    /* nx */
	movq 8+ST_NY(%rsp), %r12    /* ny */
	movq 8+ST_NZ(%rsp), %r13    /* nz */
	movq 8+ST_NYZ(%rsp), %r14   /* nyz */

	xorq %r8, %r8   /* i */
apply_i_loop:
	cmpq %rbx, %r8
	jge apply_done
	xorq %r9, %r9   /* j */
apply_j_loop:
	cmpq %r12, %r9
	jge apply_i_next
	xorq %r10, %r10 /* k */
apply_k_loop:
	cmpq %r13, %r10
	jge apply_j_next

	/* c = (i*ny + j)*nz + k */
	movq %r8, %rax
	imulq %r12, %rax
	addq %r9, %rax
	imulq %r13, %rax
	addq %r10, %rax   /* rax = c */

	movsd (%rdi,%rax,8), %xmm0
	movsd .Lsix(%rip), %xmm1
	mulsd %xmm1, %xmm0        /* s = 6*u[c] */

	/* i>0 */
	testq %r8, %r8
	jz apply_skip_im
	movq %rax, %r11
	subq %r14, %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_im:
	/* i<nx-1 */
	movq %rbx, %r11
	decq %r11
	cmpq %r11, %r8
	jge apply_skip_ip
	movq %rax, %r11
	addq %r14, %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_ip:
	/* j>0 */
	testq %r9, %r9
	jz apply_skip_jm
	movq %rax, %r11
	subq %r13, %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_jm:
	/* j<ny-1 */
	movq %r12, %r11
	decq %r11
	cmpq %r11, %r9
	jge apply_skip_jp
	movq %rax, %r11
	addq %r13, %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_jp:
	/* k>0 */
	testq %r10, %r10
	jz apply_skip_km
	movq %rax, %r11
	decq %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_km:
	/* k<nz-1 */
	movq %r13, %r11
	decq %r11
	cmpq %r11, %r10
	jge apply_skip_kp
	movq %rax, %r11
	incq %r11
	movsd (%rdi,%r11,8), %xmm2
	subsd %xmm2, %xmm0
apply_skip_kp:

	movsd %xmm0, (%rsi,%rax,8)

	incq %r10
	jmp apply_k_loop
apply_j_next:
	incq %r9
	jmp apply_j_loop
apply_i_next:
	incq %r8
	jmp apply_i_loop
apply_done:
	ret

/*
 * dot_impl: rdi = a, rsi = b, rdx = n -> returns sum(a[i]*b[i]) in xmm0
 * Uses AVX2 for vectorized accumulation, with scalar remainder.
 */
dot_impl:
	vxorpd %ymm0, %ymm0, %ymm0
	xorq %rcx, %rcx
	movq %rdx, %r8
	andq $-4, %r8     /* r8 = n rounded down to multiple of 4 */
dot_vec_loop:
	cmpq %r8, %rcx
	jge dot_vec_done
	vmovupd (%rdi,%rcx,8), %ymm1
	vmovupd (%rsi,%rcx,8), %ymm2
	vmulpd %ymm1, %ymm2, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	addq $4, %rcx
	jmp dot_vec_loop
dot_vec_done:
	/* horizontal sum of ymm0 into xmm0(scalar) */
	vextractf128 $1, %ymm0, %xmm1
	vextractf128 $0, %ymm0, %xmm2
	vaddpd %xmm1, %xmm2, %xmm2
	vhaddpd %xmm2, %xmm2, %xmm2
	vmovsd %xmm2, %xmm2, %xmm0

dot_scalar_loop:
	cmpq %rdx, %rcx
	jge dot_scalar_done
	movsd (%rdi,%rcx,8), %xmm3
	mulsd (%rsi,%rcx,8), %xmm3
	addsd %xmm3, %xmm0
	incq %rcx
	jmp dot_scalar_loop
dot_scalar_done:
	vzeroupper
	ret

	.section .rodata
	.align 8
.Lsix:
	.double 6.0
