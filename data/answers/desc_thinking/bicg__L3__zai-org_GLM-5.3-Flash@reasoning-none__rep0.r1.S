# ---------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#     s = A^T * r        (m doubles)
#     q = A   * p        (n doubles)
#
# A is n x m, row-major: element (i,j) at A[i*m + j].
# s and q are pure outputs: they are written before ever being read.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# AVX only (no AVX-512, no FMA).  No function calls.
#
# Arguments:
#   1: m -> rdi        4: s -> rcx      7: r -> 8(%rsp) (first stack argument)
#   2: n -> rsi        5: q -> r8
#   3: A -> rdx        6: p -> r9
#
# Persistent GPRs
#   rdi : m                (row length)
#   rsi : rows still to do
#   rdx : current row of A (advanced by m*8 bytes per row)
#   r8  : current element of q
#   r10 : current element of r
#   rcx : s base
#   r9  : p base
#   rax : j-bound = largest multiple of 4 <= m
#   r11 : j, element index inside a row
#
# Vector registers
#   ymm0 : scratch / zero      ymm1 : p chunk
#   ymm2 : q dot-product accumulator (4 lanes)   ymm3 : broadcast of r[i]
#   ymm4 : s chunk             ymm5 : scratch
# ---------------------------------------------------------------------------

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %r10           # r10 = r (7th argument, from the stack)
        subq    $32, %rsp               # scratch frame for the horizontal sum

# ---- phase 1: zero s[0 .. m-1] --------------------------------------------
        xorq    %r11, %r11              # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0     # all-zero vector
        .p2align 4
.Lzero4:
        leaq    4(%r11), %rax
        cmpq    %rdi, %rax
        ja      .Lzero_tail             # j+4 > m  -> scalar tail
        vmovupd %ymm0, (%rcx,%r11,8)    # s[j..j+3] = 0
        addq    $4, %r11
        jmp     .Lzero4
.Lzero_tail:
        cmpq    %rdi, %r11
        jae     .Lzero_done
        vmovsd  %xmm0, (%rcx,%r11,8)    # s[j] = 0
        addq    $1, %r11
        jmp     .Lzero_tail
.Lzero_done:

# ---- inner-loop bound: largest multiple of 4 <= m ---------------------------
        movq    %rdi, %rax
        andq    $-4, %rax

        testq   %rsi, %rsi              # (defensive) n == 0 -> nothing to do
        jz      .Ldone

# ---- phase 2: per row i:   q[i] = row . p ;   s[j] += r[i] * row[j] ---------
        .p2align 4
.Louter:                                # rdx=&A[i*m], r10=&r[i], r8=&q[i]
        vbroadcastsd (%r10), %ymm3      # every lane = r[i]
        vxorpd  %ymm2, %ymm2, %ymm2     # q accumulator = 0
        xorq    %r11, %r11              # j = 0
        cmpq    %rax, %r11
        jae     .Ltail                  # m < 4 -> straight to scalar part

        .p2align 4
.Lvec4:                                 # 4 doubles per iteration
        vmovupd (%rdx,%r11,8), %ymm0    # A[i][j .. j+3]
        vmovupd (%r9,%r11,8),  %ymm1    # p[j .. j+3]
        vmulpd  %ymm1, %ymm0, %ymm1     # A[i][j+k] * p[j+k]
        vaddpd  %ymm1, %ymm2, %ymm2     # acc += product
        vmulpd  %ymm3, %ymm0, %ymm5     # A[i][j+k] * r[i]
        vmovupd (%rcx,%r11,8), %ymm4    # s[j .. j+3]
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r11,8)    # s[j..j+3] += r[i] * A[i][j..j+3]
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lvec4

.Ltail:                                 # scalar remainder (0..3 doubles)
        cmpq    %rdi, %r11
        jae     .Lrow_end
        vmovsd  (%rdx,%r11,8), %xmm0    # a = A[i][j]
        vmulsd  (%r9,%r11,8), %xmm0, %xmm5   # a * p[j]
        vaddsd  %xmm5, %xmm2, %xmm2     # acc.lane0 += a * p[j]
        vmulsd  %xmm3, %xmm0, %xmm5     # a * r[i]
        vaddsd  (%rcx,%r11,8), %xmm5, %xmm5  # s[j] + a * r[i]
        vmovsd  %xmm5, (%rcx,%r11,8)    # s[j] = that
        addq    $1, %r11
        jmp     .Ltail

.Lrow_end:                              # q[i] = sum of the 4 accumulator lanes
        vmovupd %ymm2, (%rsp)           # spill lanes d0..d3
        vmovsd  (%rsp), %xmm0           # d0
        vaddsd  8(%rsp), %xmm0, %xmm0   # += d1
        vaddsd  16(%rsp), %xmm0, %xmm0  # += d2
        vaddsd  24(%rsp), %xmm0, %xmm0  # += d3   -> exact total
        vmovsd  %xmm0, (%r8)            # store q[i]
        addq    $8, %r8                 # next q element
        addq    $8, %r10                # next r element
        leaq    (%rdx,%rdi,8), %rdx     # advance A row by m doubles
        decq    %rsi
        jnz     .Louter

.Ldone:
        addq    $32, %rsp
        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
