/* mm3.S — GNU as, AT&T syntax, x86-64 System V

   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D, double *G);

   Computes G = (A*B) * (C*D), storing A*B in E and C*D in F.

   Phase 1: F = C * D   (nj x nm) * (nm x nl)
   Phase 2: E = A * B   (ni x nk) * (nk x nj)
   Phase 3: G = E * F   (ni x nj) * (nj x nl)

   One generic multiply kernel, written once as a macro, three uses.

   Kernel structure (row-major doubles):
     - outer loop over output rows i (down-counter %rax)
     - vector loop over columns j in blocks of 4, checked BEFORE the
       body (zero-trip when R2 < 4)
     - scalar tail loop for the remaining 1..3 columns
     - inner k loop as a down-counter (dec/jnz from K): runs K times
     - only vmulpd/vaddpd/vmulsd/vaddsd (no FMA needed); all
       loads/stores unaligned; no reads/stores beyond array bounds
       (vector blocks only touch j..j+3 with j+3 < R2 & ~3, i.e.
       entirely inside the vector part, and the vector part never
       runs when R2 < 4)

   Entry regs: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
   Stack args at entry: +8 A, +16 B, +24 F, +32 C, +40 D, +48 G
   After prologue (6 pushes + sub 56 = 104): rsp+112 A, +120 B,
   +128 F, +136 C, +144 D, +152 G.

   Callee-saved across phases: rbx=ni rbp=nj r12=nk r13=nl r14=nm r15=E
   Kernel temps: rax rdx rdi r11 r8 r10 r9 rsi rcx, ymm0-3 / xmm0-3.
   The macro never touches rbx/rbp/r12/r13/r14/r15, so the dimension
   registers used as R1/R2/K by each instantiation are never clobbered.
*/

	.text
	.globl	mm3
	.type	mm3, @function

/* MATMUL out, x, y, R1, R2, K
   out = X(R1 x K) * Y(K x R2);  R1/R2/K are 64-bit GPRs holding counts;
   out/x/y are either memory operands (stack slots) or GPRs.        */
.macro MATMUL out, x, y, R1, R2, K
	movq	\R2, %rdx
	shlq	$3, %rdx		/* rdx = R2*8 = Y / out row stride, bytes */
	movq	\out, %r8		/* r8 = out row 0                        */
	movq	\x, %r10		/* r10 = X row 0                         */
	movq	\R1, %rax		/* rax = i loop counter                  */
.Li\@:
	movq	\R2, %r11
	andq	$-4, %r11
	shlq	$3, %r11		/* r11 = (R2 & ~3)*8, vector bound bytes */
	xorl	%edi, %edi		/* rdi = j byte offset                   */
.Lvec\@:
	cmpq	%r11, %rdi		/* zero-trip when R2 < 4                 */
	jae	.Ltailchk\@
	movq	\y, %r9			/* r9 = Y row 0                          */
	movq	%r10, %rsi		/* rsi = X row i                         */
	movq	\K, %rcx		/* rcx = k loop counter (down from K)    */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0                       */
.Lk\@:
	vbroadcastsd	(%rsi), %ymm1		/* X[i*K + k]       */
	vmovupd		(%r9,%rdi), %ymm2	/* Y[k*R2 + j..j+3] */
	vmulpd		%ymm1, %ymm2, %ymm3
	vaddpd		%ymm3, %ymm0, %ymm0
	addq	$8, %rsi
	addq	%rdx, %r9
	decq	%rcx
	jnz	.Lk\@
	vmovupd	%ymm0, (%r8,%rdi)	/* out[i*R2 + j..j+3] */
	addq	$32, %rdi
	jmp	.Lvec\@
.Ltailchk\@:
	/* scalar tail: j = (R2 & ~3) .. R2-1 (0..3 iterations) */
	movq	\R2, %rcx
	andq	$3, %rcx
	jz	.Lnotail\@
.Ltail\@:
	movq	\y, %r9
	movq	%r10, %rsi
	movq	\K, %r11		/* r11 = k loop counter (down) */
	vxorpd	%xmm0, %xmm0, %xmm0
.Ltl\@:
	vmovsd	(%rsi), %xmm1		/* X[i*K + k]   */
	vmovsd	(%r9,%rdi), %xmm2	/* Y[k*R2 + j]  */
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	addq	$8, %rsi
	addq	%rdx, %r9
	decq	%r11
	jnz	.Ltl\@
	vmovsd	%xmm0, (%r8,%rdi)	/* out[i*R2 + j] */
	addq	$8, %rdi
	decq	%rcx
	jnz	.Ltail\@
.Lnotail\@:
	leaq	(%r10,\K,8), %r10	/* advance X row ptr by K*8 bytes */
	addq	%rdx, %r8		/* advance out row ptr by R2*8    */
	decq	%rax
	jnz	.Li\@
.endm

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp

	movq	%rdi, %rbx		/* ni */
	movq	%rsi, %rbp		/* nj */
	movq	%rdx, %r12		/* nk */
	movq	%rcx, %r13		/* nl */
	movq	%r8,  %r14		/* nm */
	movq	%r9,  %r15		/* E  */

	/* Phase 1: F = C * D ; out=F (rsp+128), X=C (rsp+136),
	            Y=D (rsp+144); R1=nj, R2=nl, K=nm */
	MATMUL	128(%rsp), 136(%rsp), 144(%rsp), %rbp, %r13, %r14

	/* Phase 2: E = A * B ; out=E (r15), X=A (rsp+112),
	            Y=B (rsp+120); R1=ni, R2=nj, K=nk */
	MATMUL	%r15, 112(%rsp), 120(%rsp), %rbx, %rbp, %r12

	/* Phase 3: G = E * F ; out=G (rsp+152), X=E (r15),
	            Y=F (rsp+128); R1=ni, R2=nl, K=nj */
	MATMUL	152(%rsp), %r15, 128(%rsp), %rbx, %r13, %rbp

	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
