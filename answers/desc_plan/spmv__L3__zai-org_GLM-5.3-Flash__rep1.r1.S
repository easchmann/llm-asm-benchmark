/* spmv - CSR sparse matrix-vector multiply (AVX2), GNU as / AT&T syntax.
   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
   SysV: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y on stack.
   Note: vgatherqpd zeroes the bits of its mask operand after the gather,
   so the all-ones mask must be reloaded before *every* gather.
*/
	.text
	.globl spmv
spmv:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq  56(%rsp), %rbx         /* y output pointer                  */
	movq  %r9,      %rbp         /* x base (fixed)                    */
	movq  %rcx,     %r12         /* col base (fixed)                  */
	movq  %rdi,     %r15         /* outer row loop counter            */
	                             /* %r8 = val base (fixed)            */
	                             /* %rdx = rowptr base (fixed)        */

	/* ymm7 = constant all-ones double mask (never modified) */
	vxorpd      %ymm7, %ymm7, %ymm7
	vcmppd      $0, %ymm7, %ymm7, %ymm7   /* EQ: all lanes true -> all ones */

.Lrow_loop:
	/* start/end/len for this row */
	movq  (%rdx),    %rax        /* start = rowptr[i]                 */
	movq  8(%rdx),   %r10        /* end   = rowptr[i+1]               */
	subq  %rax,      %r10        /* len   = end - start (may be 0)    */

	/* per-row pointers into col[] and val[] */
	leaq  (%r12,%rax,8), %r13     /* &col[start]                       */
	leaq  (%r8, %rax,8), %r14     /* &val[start]                       */

	/* split len into 4-wide chunks and a scalar tail */
	movq  %r10,      %r11
	shrq  $2,        %r11         /* vector iteration count            */
	andq  $3,        %r10         /* scalar tail count (0..3)          */

	vxorpd %ymm0, %ymm0, %ymm0    /* row accumulator = 0               */

	testq %r11, %r11
	jz    .Lvec_done
.Lvec_loop:
	vmovdqu  (%r13), %ymm4        /* four 64-bit column indices        */
	vmovupd  (%r14), %ymm1        /* four double values                */
	vmovapd  %ymm7,  %ymm6        /* reload all-ones gather mask       */
	vgatherqpd %ymm6, (%rbp,%ymm4,8), %ymm2   /* gather x[col], mask destroyed */
	vmulpd   %ymm2, %ymm1, %ymm5
	vaddpd   %ymm5, %ymm0, %ymm0
	addq  $32, %r13
	addq  $32, %r14
	decq  %r11
	jnz   .Lvec_loop
.Lvec_done:
	/* horizontal reduce ymm0 -> scalar in xmm1 */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd   %xmm0, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd   %xmm2, %xmm1, %xmm1

	/* scalar tail: 0..3 remaining nonzeros, added onto vector partial sum */
	testq %r10, %r10
	jz    .Ltail_done
.Ltail_loop:
	movq   (%r13), %rax           /* column index                      */
	vaddsd (%rbp,%rax,8), %xmm1, %xmm1   /* partial += x[index]        */
	addq  $8, %r13
	addq  $8, %r14
	decq  %r10
	jnz   .Ltail_loop
.Ltail_done:
	/* store result for this row */
	vmovsd %xmm1, (%rbx)
	addq  $8,  %rbx
	addq  $8,  %rdx
	decq  %r15
	jnz   .Lrow_loop

	vzeroupper
	movq  0(%rsp),  %r15
	movq  8(%rsp),  %r14
	movq  16(%rsp), %r13
	movq  24(%rsp), %r12
	movq  32(%rsp), %rbp
	movq  40(%rsp), %rbx
	addq  $48, %rsp
	ret
	.section .note.GNU-stack,"",@progbits
