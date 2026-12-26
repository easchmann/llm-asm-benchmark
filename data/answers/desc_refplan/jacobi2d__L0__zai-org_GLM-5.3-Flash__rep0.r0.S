/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * AT&T syntax, System V AMD64 ABI.
 * tsteps -> %rdi, n -> %rsi, A -> %rdx, B -> %rcx
 *
 * Each Jacobi sweep is a "half-step" that computes the destination from
 * the source; A and B alternate as source/destination, so there are
 * 2 * tsteps half-steps. Only interior elements (1 <= i,j <= n-2) are
 * written; the border rows/columns are never touched.
 *
 * Per row registers:
 *   %rbx -> source row i-1
 *   %r10 -> source row i
 *   %r12 -> source row i+1
 *   %r11 -> destination row i
 *   (%rdx : source base, %rcx : destination base; swapped each half-step)
 *
 * Column loop: %r9 is j (1 .. n-2). Vector part computes j in
 * 1 .. ((n-2) & -4) in chunks of 4 (limit kept in %rax, exclusive),
 * scalar tail handles the remaining columns.
 *
 * %ymm15 holds 0.2 broadcast.  %ymm0/%xmm0 are temporaries.
 * %r13 keeps n-1 (row and column loop bound). %r8 is the row index i.
 */

	.section .rodata
	.align 32
.Lpoint2:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
 push %rbx
 push %r12
 push %r13

 add %rdi, %rdi                      /* 2 * tsteps half-steps */
 lea -1(%rsi), %r13                  /* %r13 = n - 1 */
 vbroadcastsd .Lpoint2(%rip), %ymm15 /* ymm15 = 0.2, 0.2, 0.2, 0.2 */

.Lhalf:
 /* --- set up row pointers for this half-step --- */
 mov %rdx, %rbx                      /* source row 0   (i-1) */
 lea (%rdx,%rsi,8), %r10             /* source row 1   (i)   */
 lea (%r10,%rsi,8), %r12             /* source row 2   (i+1) */
 lea (%rcx,%rsi,8), %r11             /* destination row 1     */

 /* vector limit: 1 + ((n - 2) & -4)  (exclusive) */
 mov %rsi, %rax
 sub $2, %rax
 and $-4, %rax
 add $1, %rax

 mov $1, %r8                         /* i = 1 */
.Lrow:
 mov $1, %r9                         /* j = 1 */
 cmp %rax, %r9
 jae .Lvec_done

.Lvec_loop:
 vmovupd (%r10,%r9,8), %ymm0         /* centre A[i][j] */
 vaddpd -8(%r10,%r9,8), %ymm0, %ymm0 /* + A[i][j-1] */
 vaddpd 8(%r10,%r9,8), %ymm0, %ymm0  /* + A[i][j+1] */
 vaddpd (%r12,%r9,8), %ymm0, %ymm0   /* + A[i+1][j] */
 vaddpd (%rbx,%r9,8), %ymm0, %ymm0   /* + A[i-1][j] */
 vmulpd %ymm15, %ymm0, %ymm0         /* * 0.2 */
 vmovupd %ymm0, (%r11,%r9,8)
 add $4, %r9
 cmp %rax, %r9
 jb .Lvec_loop
.Lvec_done:

 cmp %r13, %r9                       /* scalar tail: while j < n-1 */
 jae .Lrow_done
.Lsca_loop:
 vmovsd (%r10,%r9,8), %xmm0          /* centre */
 vaddsd -8(%r10,%r9,8), %xmm0, %xmm0 /* + left */
 vaddsd 8(%r10,%r9,8), %xmm0, %xmm0  /* + right */
 vaddsd (%r12,%r9,8), %xmm0, %xmm0   /* + below */
 vaddsd (%rbx,%r9,8), %xmm0, %xmm0   /* + above */
 vmulsd %xmm15, %xmm0, %xmm0         /* * 0.2 */
 vmovsd %xmm0, (%r11,%r9,8)
 inc %r9
 cmp %r13, %r9
 jb .Lsca_loop

.Lrow_done:
 /* advance all four row pointers by one row (8*n bytes) */
 lea (%rbx,%rsi,8), %rbx
 lea (%r10,%rsi,8), %r10
 lea (%r12,%rsi,8), %r12
 lea (%r11,%rsi,8), %r11
 inc %r8
 cmp %r13, %r8                       /* row loop while i < n-1 */
 jb .Lrow

 /* swap source and destination for the next half-step */
 mov %rdx, %rax
 mov %rcx, %rdx
 mov %rax, %rcx

 dec %rdi
 jnz .Lhalf

 pop %r13
 pop %r12
 pop %rbx
 vzeroupper
 ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
