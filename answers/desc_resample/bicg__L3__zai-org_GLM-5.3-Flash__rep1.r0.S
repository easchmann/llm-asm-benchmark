# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# computes: s = A^T * r   (m elements)
#           q = A   * p   (n elements)
#
# A is n x m row-major: A[i*m + j]
#
# Per row i of A:
#   q[i]   = sum_j A[i*m+j] * p[j]        (dot product)
#   s[j]  += A[i*m+j] * r[i]              (axpy accumulation)
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX / AVX2 (no AVX-512), no external calls.

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # SysV: rdi=m rsi=n rdx=A rcx=s r8=q r9=p  stack[0]=r (7th arg)
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        # stack: ret addr at 40(%rsp) after 5 pushes? ret at 40? -> 8 + 5*8 = 48
        movq    48(%rsp), %r14          # %r14 = r pointer

        movq    %rdx, %rbx              # %rbx = pointer to current row of A

        # ---------------- zero s (m doubles) ----------------
        movq    %rdi, %rax
        salq    $3, %rax                # %rax = 8*m  (bytes in s)
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r10d, %r10d
.Lzero_vec:
        leaq    32(%r10), %r11
        cmpq    %rax, %r11
        ja      .Lzero_tail
        vmovupd %ymm0, (%rcx,%r10)
        addq    $32, %r10
        jmp     .Lzero_vec
.Lzero_tail:
        vxorpd  %xmm1, %xmm1, %xmm1
.Lzero_scalar:
        cmpq    %rax, %r10
        jae     .Lzero_done
        vmovsd  %xmm1, (%rcx,%r10)
        addq    $8, %r10
        jmp     .Lzero_scalar
.Lzero_done:

        # ---------------- setup loop bounds ----------------
        movq    %rdi, %r15
        andq    $-4, %r15
        salq    $3, %r15                # %r15 = 8 * (m & ~3) : vector part end
        movq    %rdi, %r13
        salq    $3, %r13                # %r13 = 8 * m        : row end / row stride

.Lrow_loop:
        # broadcast r[i] into %ymm4 (vector) and %xmm7 (scalar for tail)
        vbroadcastsd    (%r14), %ymm4
        vmovsd          (%r14), %xmm7

        vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator for q[i]
        vxorpd  %xmm6, %xmm6, %xmm6     # scalar accumulator for q[i] tail
        xorl    %r12d, %r12d            # %r12 = byte offset j within row

.Lvec_loop:
        cmpq    %r15, %r12
        jae     .Ltail_loop
        # %ymm0 = A[i*m+j .. j+3]
        vmovupd (%rbx,%r12), %ymm0
        # s[j..j+3] += A * r[i]
        vmulpd  %ymm4, %ymm0, %ymm2
        vmovupd (%rcx,%r12), %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r12)
        # q acc += A * p[j..j+3]
        vmulpd  (%r9,%r12), %ymm0, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $32, %r12
        jmp     .Lvec_loop

.Ltail_loop:
        cmpq    %r13, %r12
        jae     .Lrow_end
        # load A element (scalar)
        vmovsd  (%rbx,%r12), %xmm0
        # s[j] += A * r[i]
        vmulsd  %xmm7, %xmm0, %xmm1
        vmovsd  (%rcx,%r12), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%r12)
        # q tail acc += A * p[j]
        vmulsd  (%r9,%r12), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        addq    $8, %r12
        jmp     .Ltail_loop

.Lrow_end:
        # horizontal sum of %ymm3 (4 partial sums) plus scalar tail acc %xmm6
        vextractf128 $1, %ymm3, %xmm1   # %xmm1 = [s2, s3]
        vaddpd  %xmm3, %xmm1, %xmm1     # %xmm1 = [s0+s2, s1+s3]
        vunpckhpd %xmm1, %xmm1, %xmm2   # %xmm2 = [s1+s3, s1+s3]
        vaddsd  %xmm2, %xmm1, %xmm1     # full sum (low lane)
        vaddsd  %xmm6, %xmm1, %xmm1     # add scalar tail accumulation
        vmovsd  %xmm1, (%r8)            # q[i] = result

        # advance row pointer, r pointer, q pointer
        addq    %r13, %rbx              # next row of A (8*m bytes)
        addq    $8, %r14                # next r element
        addq    $8, %r8                 # next q element

        decq    %rsi
        jne     .Lrow_loop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   bicg, .-bicg
