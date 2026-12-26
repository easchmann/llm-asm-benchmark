# ---------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s = A^T * r   (m doubles)   ->  s[j] = sum_i A[i][j] * r[i]
#   q = A   * p   (n doubles)   ->  q[i] = sum_j A[i][j] * p[j]
#
# A is n x m, row-major: A[i][j] = A[i*m + j].  m, n >= 1 at run time.
# s and q are pure outputs: s is zeroed before being updated, q is only
# ever written after its full dot product is accumulated in a register.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI:
#   arg1 m  -> rdi        arg4 s  -> rcx        arg7 r -> 8(%rsp)
#   arg2 n  -> rsi        arg5 q  -> r8
#   arg3 A  -> rdx        arg6 p  -> r9
#
# Register usage (all caller-saved, nothing needs preserving):
#   rdi = m                     (kept)
#   rsi = rows remaining        (counts down)
#   rdx = &A[i*m], advanced by 8*m per row
#   rcx = s base
#   r8  = &q[i], advanced by 8 per row
#   r9  = p base
#   r10 = &r[i], advanced by 8 per row
#   r11 = j index
#   xmm0 = q[i] accumulator (single sequential sum, no lane splitting)
#   xmm1 = A element / scratch
#   xmm2 = r[i]
#
# Accumulation order matches the naive C reference exactly:
#   - q[i]: products added sequentially with j ascending
#   - s[j]: for each column j the row terms are added with i ascending,
#           starting from a true +0.0, so the result is bit-identical to the
#           scalar reference regardless of which loop nesting it uses.
# ---------------------------------------------------------------------------

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10           # %r10 = &r[0] (7th argument, on stack)

# ---- phase 1: s[0 .. m-1] = +0.0 -------------------------------------------
        xorq    %r11, %r11              # j = 0
.Lzero:
        cmpq    %rdi, %r11              # j < m ?
        jae     .Lzeroed
        movq    $0, (%rcx,%r11,8)       # s[j] = 0.0 (bit pattern of +0.0)
        addq    $1, %r11
        jmp     .Lzero
.Lzeroed:

        testq   %rsi, %rsi              # (defensive) n == 0 -> done
        jz      .Ldone

# ---- phase 2: one matrix row per iteration ---------------------------------
        .p2align 4
.Lrow:                                  # rdx=&A[i*m], r10=&r[i], r8=&q[i]

        # q[i] = sum_{j=0}^{m-1} A[i][j] * p[j]   (plain sequential sum)
        vxorpd  %xmm0, %xmm0, %xmm0     # acc = +0.0
        xorq    %r11, %r11
.Lq_loop:
        cmpq    %rdi, %r11              # j < m ?
        jae     .Lq_store
        vmovsd  (%rdx,%r11,8), %xmm1    # a = A[i][j]
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # a *= p[j]
        vaddsd  %xmm1, %xmm0, %xmm0     # acc += a * p[j]
        addq    $1, %r11
        jmp     .Lq_loop
.Lq_store:
        vmovsd  %xmm0, (%r8)            # q[i] = acc
        addq    $8, %r8                 # &q[i+1]

        # s[j] += A[i][j] * r[i]  for j = 0 .. m-1   (row i of A^T * r)
        vmovsd  (%r10), %xmm2           # ri = r[i]
        xorq    %r11, %r11
.Ls_loop:
        cmpq    %rdi, %r11              # j < m ?
        jae     .Lrow_next
        vmovsd  (%rdx,%r11,8), %xmm1    # a = A[i][j]
        vmulsd  %xmm2, %xmm1, %xmm1     # a * r[i]
        vaddsd  (%rcx,%r11,8), %xmm1, %xmm1  # s[j] + a * r[i]
        vmovsd  %xmm1, (%rcx,%r11,8)    # s[j] = that
        addq    $1, %r11
        jmp     .Ls_loop

.Lrow_next:
        addq    $8, %r10                # &r[i+1]
        leaq    (%rdx,%rdi,8), %rdx     # &A[(i+1)*m]
        decq    %rsi                    # one row done
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
