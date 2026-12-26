# ============================================================================
#  gemver  (PolyBench-style kernel) -- x86-64 Linux, System V ABI, AT&T syntax
#
#  void gemver(long n, double alpha, double beta, double *A,
#              const double *u1, const double *v1,
#              const double *u2, const double *v2,
#              double *w, double *x, const double *y, const double *z)
#
#  Steps, in order (each one uses the results of the previous ones):
#      1)  A[i][j]  += u1[i]*v1[j] + u2[i]*v2[j]
#      2)  x[i]     += beta * A[j][i] * y[j],   then   x[i] += z[i]
#      3)  w[i]     += alpha * A[i][j] * x[j]
#
#  Argument registers (integer-class args take integer registers in order,
#  floating-point args take xmm0.. in order):
#      n    -> %rdi        alpha -> %xmm0      beta  -> %xmm1
#      A    -> %rsi        u1    -> %rdx       v1    -> %rcx
#      u2   -> %r8         v2    -> %r9
#      w, x, y, z are stack args: at function entry (rsp = entry rsp, pointing
#      at the return address) they sit at 8, 16, 24, 32(%rsp).  After six
#      8-byte pushes and a 24-byte sub (rsp is 72 bytes lower than at entry)
#      they are at 80, 88, 96, 104(%rsp).
#
#  Uses 256-bit AVX for the hot loops and VEX-encoded scalar ops for the
#  remainders (no AVX-512, no FMA, no external calls).  All packed memory
#  operands are VEX-encoded, hence may be unaligned.  The operation and
#  accumulation order matches the straightforward scalar C code exactly:
#    - step 2 merely interchanges the two loops so A is read contiguously;
#      the order in which terms are added to any x[i] (ascending j) and the
#      association ((beta*A[j][i])*y[j]) are unchanged.
#    - step 3 computes the products (alpha*A[i][j])*x[j] 4-wide with AVX,
#      but adds them to the running value of w[i] one at a time in ascending
#      j order, exactly like the scalar reference, and writes w[i] back once
#      per row.  (An earlier version erroneously added the term for column j
#      into w[j] instead of accumulating it into w[i].)
# ============================================================================

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function

gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $24, %rsp               # scratch: alpha @ (%rsp), beta @ 8(%rsp)

        vmovsd  %xmm0, (%rsp)           # save alpha
        vmovsd  %xmm1, 8(%rsp)          # save beta

        mov     %rdi, %r12              # r12 = n
        and     $-4, %rdi               # rdi = n & ~3   (vector element count)
        mov     %rsi, %rbp              # rbp = A (base)
        mov     80(%rsp), %r13          # r13 = w        (entry rsp = rsp+72)
        mov     88(%rsp), %r14          # r14 = x
        mov     96(%rsp), %r15          # r15 = y
        mov     %r12, %r11
        shl     $3, %r11                # r11 = 8*n (A row stride in bytes)

# ---------------------------------------------------------------- step 1
# A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
        mov     %rbp, %rbx              # rbx -> current row of A
        xor     %r10d, %r10d            # row index i = 0
.Lstep1_row:
        vbroadcastsd (%rdx,%r10,8), %ymm0     # u1[i]
        vbroadcastsd (%r8,%r10,8), %ymm1      # u2[i]
        xor     %eax, %eax                    # column index j = 0
        cmp     %rdi, %rax
        jae     .Lstep1_tail
.Lstep1_vec:
        vmulpd  (%rcx,%rax,8), %ymm0, %ymm2   # u1[i] * v1[j..j+3]
        vmulpd  (%r9,%rax,8), %ymm1, %ymm3    # u2[i] * v2[j..j+3]
        vaddpd  (%rbx,%rax,8), %ymm2, %ymm2   # A + u1[i]*v1[j..]
        vaddpd  %ymm3, %ymm2, %ymm2           #   + u2[i]*v2[j..]
        vmovupd %ymm2, (%rbx,%rax,8)
        add     $4, %rax
        cmp     %rdi, %rax
        jb      .Lstep1_vec
.Lstep1_tail:                                 # remaining n mod 4 elements
        cmp     %r12, %rax
        jae     .Lstep1_next
        vmulsd  (%rcx,%rax,8), %xmm0, %xmm2
        vmulsd  (%r9,%rax,8), %xmm1, %xmm3
        vaddsd  (%rbx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%rax,8)
        inc     %rax
        jmp     .Lstep1_tail
.Lstep1_next:
        add     %r11, %rbx              # advance to next row of A
        inc     %r10
        cmp     %r12, %r10
        jb      .Lstep1_row

# ---------------------------------------------------------------- step 2
# x[i] = x[i] + beta*A[j][i]*y[j] : loops interchanged (row of A outside)
# so A is read contiguously; the ascending-j accumulation order per x[i]
# and the term association are identical to the scalar reference.
        vbroadcastsd 8(%rsp), %ymm4           # beta
        mov     %rbp, %rbx
        xor     %r10d, %r10d                  # row counter j = 0
.Lstep2_row:
        vbroadcastsd (%r15,%r10,8), %ymm5     # y[j]
        xor     %eax, %eax                    # column index i = 0
        cmp     %rdi, %rax
        jae     .Lstep2_tail
.Lstep2_vec:
        vmulpd  (%rbx,%rax,8), %ymm4, %ymm6   # beta * A[j][i..i+3]
        vmulpd  %ymm5, %ymm6, %ymm6           #      * y[j]
        vaddpd  (%r14,%rax,8), %ymm6, %ymm6   # x + term
        vmovupd %ymm6, (%r14,%rax,8)
        add     $4, %rax
        cmp     %rdi, %rax
        jb      .Lstep2_vec
.Lstep2_tail:
        cmp     %r12, %rax
        jae     .Lstep2_next
        vmulsd  (%rbx,%rax,8), %xmm4, %xmm6
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  (%r14,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r14,%rax,8)
        inc     %rax
        jmp     .Lstep2_tail
.Lstep2_next:
        add     %r11, %rbx
        inc     %r10
        cmp     %r12, %r10
        jb      .Lstep2_row

# x[i] = x[i] + z[i]
        mov     104(%rsp), %rsi         # rsi = z
        xor     %eax, %eax
        cmp     %rdi, %rax
        jae     .Laddz_tail
.Laddz_vec:
        vmovupd (%r14,%rax,8), %ymm6
        vaddpd  (%rsi,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, (%r14,%rax,8)
        add     $4, %rax
        cmp     %rdi, %rax
        jb      .Laddz_vec
.Laddz_tail:
        cmp     %r12, %rax
        jae     .Laddz_done
        vmovsd  (%rsi,%rax,8), %xmm6
        vaddsd  (%r14,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r14,%rax,8)
        inc     %rax
        jmp     .Laddz_tail
.Laddz_done:

# ---------------------------------------------------------------- step 3
# w[i] = w[i] + alpha*A[i][j]*x[j]
#
# The running value of w[i] is kept in %xmm3.  The products
# (alpha*A[i][j..j+3]) * x[j..j+3] are computed 4-wide with AVX, but they
# are added to %xmm3 one at a time in ascending j order, so the rounding
# sequence per w[i] is exactly that of the scalar reference.  w[i] is
# stored back once at the end of the row.
        vbroadcastsd (%rsp), %ymm4            # alpha
        mov     %rbp, %rbx
        xor     %r10d, %r10d                  # row counter i = 0
.Lstep3_row:
        vmovsd  (%r13,%r10,8), %xmm3          # c = w[i]
        xor     %eax, %eax                    # column index j = 0
        cmp     %rdi, %rax
        jae     .Lstep3_tail
.Lstep3_vec:
        vmulpd  (%rbx,%rax,8), %ymm4, %ymm2   # alpha * A[i][j..j+3]
        vmulpd  (%r14,%rax,8), %ymm2, %ymm2   #       * x[j..j+3]
        vaddsd  %xmm2, %xmm3, %xmm3           # c += p_j     (lane 0)
        vpermilpd $1, %xmm2, %xmm1            # move lane 1 -> lane 0
        vaddsd  %xmm1, %xmm3, %xmm3           # c += p_{j+1} (lane 1)
        vextractf128 $1, %ymm2, %xmm1         # lanes 2 and 3
        vaddsd  %xmm1, %xmm3, %xmm3           # c += p_{j+2} (lane 2)
        vpermilpd $1, %xmm1, %xmm1            # move lane 3 -> lane 0
        vaddsd  %xmm1, %xmm3, %xmm3           # c += p_{j+3} (lane 3)
        add     $4, %rax
        cmp     %rdi, %rax
        jb      .Lstep3_vec
.Lstep3_tail:                                 # remaining n mod 4 elements
        cmp     %r12, %rax
        jae     .Lstep3_store
        vmulsd  (%rbx,%rax,8), %xmm4, %xmm2   # alpha * A[i][j]
        vmulsd  (%r14,%rax,8), %xmm2, %xmm2   #       * x[j]
        vaddsd  %xmm2, %xmm3, %xmm3           # c += term
        inc     %rax
        jmp     .Lstep3_tail
.Lstep3_store:
        vmovsd  %xmm3, (%r13,%r10,8)          # w[i] = c
        add     %r11, %rbx
        inc     %r10
        cmp     %r12, %r10
        jb      .Lstep3_row

        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemver, .-gemver
