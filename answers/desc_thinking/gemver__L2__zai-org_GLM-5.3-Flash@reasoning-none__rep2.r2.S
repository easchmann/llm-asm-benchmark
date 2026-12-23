# =============================================================================
#  gemver -- x86-64 System V, GNU assembler, AT&T syntax
#
#  void gemver(long n, double alpha, double beta,
#              double *A, const double *u1, const double *v1,
#              const double *u2, const double *v2,
#              double *w, double *x, const double *y, const double *z);
#
#  Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#  Step 2: x[i]    += beta * A[j][i] * y[j]   (all j, ascending)  then x[i] += z[i]
#  Step 3: w[i]    += alpha * A[i][j] * x[j]
#
#  A is n x n row-major.  Vectorized with 256-bit AVX ops (AVX2 only for
#  register broadcasts), 4 doubles per iteration, plus a scalar tail for
#  n & 3 remaining columns.  IMPORTANT: since n is a runtime value, when
#  n < 4 the vector limit (n & ~3) is 0; the vector loops must be skipped
#  entirely in that case, otherwise a single 32-byte load/store would
#  access elements outside the (valid, 1..3 element) arrays.
#
#  Register args: n=%rdi alpha=%xmm0 beta=%xmm1 A=%rsi u1=%rdx v1=%rcx
#                 u2=%r8 v2=%r9   stack: w,x,y,z (after 6 pushes: 56/64/72/80)
# =============================================================================
        .text
        .globl  gemver
        .p2align 4
        .type   gemver, @function
gemver:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vmovapd %xmm0, %xmm6            # alpha
        vmovapd %xmm1, %xmm7            # beta
        mov     %rdi, %rbp              # n
        mov     %rsi, %rbx              # A
        mov     56(%rsp), %r14          # w
        mov     64(%rsp), %r12          # x
        mov     72(%rsp), %r13          # y
        mov     80(%rsp), %r15          # z

        mov     %rbx, %r10              # -> current row of A
        mov     %rdi, %rsi
        and     $-4, %rsi               # vector limit = n & ~3
        lea     (%rdx,%rdi,8), %rax     # end of u1

# ------------------------- A += u1 v1^T + u2 v2^T ---------------------------
.L1row:
        vbroadcastsd (%rdx), %ymm0      # u1[i]
        vbroadcastsd (%r8),  %ymm1      # u2[i]
        xor     %r11d, %r11d            # j = 0
        test    %rsi, %rsi              # n < 4: no full 4-lane groups
        je      .L1t
.L1v:
        vmovupd (%r10,%r11,8), %ymm2    # A[i][j..j+3]
        vmovupd (%rcx,%r11,8), %ymm3    # v1[j..j+3]
        vmulpd  %ymm0, %ymm3, %ymm3     # u1[i]*v1[j..]
        vmovupd (%r9,%r11,8),  %ymm4    # v2[j..j+3]
        vmulpd  %ymm1, %ymm4, %ymm4     # u2[i]*v2[j..]
        vaddpd  %ymm4, %ymm3, %ymm3     # u1v1 + u2v2
        vaddpd  %ymm3, %ymm2, %ymm2     # += A[i][j..]
        vmovupd %ymm2, (%r10,%r11,8)
        add     $4, %r11
        cmp     %rsi, %r11
        jb      .L1v
.L1t:                                   # remaining n & 3 columns (scalar)
        cmp     %rdi, %r11
        jae     .L1next
        vmovsd  (%rcx,%r11,8), %xmm3    # v1[j]
        vmulsd  %xmm0, %xmm3, %xmm3     # u1[i]*v1[j]
        vmovsd  (%r9,%r11,8),  %xmm4    # v2[j]
        vmulsd  %xmm1, %xmm4, %xmm4     # u2[i]*v2[j]
        vaddsd  %xmm4, %xmm3, %xmm3     # u1v1 + u2v2
        vmovsd  (%r10,%r11,8), %xmm2    # A[i][j]
        vaddsd  %xmm3, %xmm2, %xmm2     # A[i][j] += ...
        vmovsd  %xmm2, (%r10,%r11,8)
        inc     %r11
        jmp     .L1t
.L1next:
        lea     (%r10,%rdi,8), %r10     # next row of A
        add     $8, %rdx                # ++u1
        add     $8, %r8                 # ++u2
        cmp     %rax, %rdx
        jb      .L1row

# ------------------------------ x += beta*A^T*y -----------------------------
#  (loop over rows j of A so A is read contiguously; each x[i] still gets its
#   terms in ascending-j order, exactly like the naive i-outer reference)
        vbroadcastsd %xmm7, %ymm7       # beta          (AVX2 reg. broadcast)
        mov     %rbx, %r10              # -> row j of A
        lea     (%r13,%rdi,8), %rax     # end of y
.L2row:
        vbroadcastsd (%r13), %ymm1      # y[j]
        xor     %r11d, %r11d            # i = 0
        test    %rsi, %rsi              # n < 4: no full 4-lane groups
        je      .L2t
.L2v:
        vmovupd (%r10,%r11,8), %ymm2    # A[j][i..i+3]
        vmulpd  %ymm7, %ymm2, %ymm3     # beta * A[j][i..]
        vmulpd  %ymm1, %ymm3, %ymm3     #        * y[j]
        vmovupd (%r12,%r11,8), %ymm4    # x[i..i+3]
        vaddpd  %ymm3, %ymm4, %ymm4     # x += term
        vmovupd %ymm4, (%r12,%r11,8)
        add     $4, %r11
        cmp     %rsi, %r11
        jb      .L2v
.L2t:                                   # remaining n & 3 columns (scalar)
        cmp     %rdi, %r11
        jae     .L2next
        vmovsd  (%r10,%r11,8), %xmm2    # A[j][i]
        vmulsd  %xmm7, %xmm2, %xmm2     # beta * A[j][i]
        vmulsd  %xmm1, %xmm2, %xmm2     #        * y[j]
        vmovsd  (%r12,%r11,8), %xmm4    # x[i]
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%r11,8)
        inc     %r11
        jmp     .L2t
.L2next:
        lea     (%r10,%rdi,8), %r10     # next row of A
        add     $8, %r13                # ++y
        cmp     %rax, %r13
        jb      .L2row

# ---------------------------------- x += z ----------------------------------
        xor     %r11d, %r11d
        test    %rsi, %rsi              # n < 4: no full 4-lane groups
        je      .L2zt
.L2zv:
        vmovupd (%r15,%r11,8), %ymm3    # z[i..i+3]
        vmovupd (%r12,%r11,8), %ymm4    # x[i..i+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r12,%r11,8)
        add     $4, %r11
        cmp     %rsi, %r11
        jb      .L2zv
.L2zt:
        cmp     %rdi, %r11
        jae     .L3start
        vmovsd  (%r15,%r11,8), %xmm3
        vmovsd  (%r12,%r11,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%r11,8)
        inc     %r11
        jmp     .L2zt

# ----------------------------- w += alpha*(A*x) ------------------------------
.L3start:
        vbroadcastsd %xmm6, %ymm6       # alpha          (AVX2 reg. broadcast)
        mov     %rbx, %r10              # -> row i of A
        lea     (%r14,%rdi,8), %rax     # end of w
.L3row:
        vxorpd  %ymm5, %ymm5, %ymm5     # 4 partial sums for SIMD reduction
        vxorpd  %xmm4, %xmm4, %xmm4     # scalar accumulator for the tail
        xor     %r11d, %r11d            # j = 0
        test    %rsi, %rsi              # n < 4: no full 4-lane groups
        je      .L3t
.L3v:
        vmovupd (%r10,%r11,8), %ymm2    # A[i][j..j+3]
        vmulpd  %ymm6, %ymm2, %ymm2     # alpha * A[i][j..]
        vmulpd  (%r12,%r11,8), %ymm2, %ymm3   #        * x[j..]
        vaddpd  %ymm3, %ymm5, %ymm5
        add     $4, %r11
        cmp     %rsi, %r11
        jb      .L3v
.L3t:                                   # remaining n & 3 columns (scalar)
        cmp     %rdi, %r11
        jae     .L3red
        vmovsd  (%r10,%r11,8), %xmm2    # A[i][j]
        vmulsd  %xmm6, %xmm2, %xmm2     # alpha * A[i][j]
        vmulsd  (%r12,%r11,8), %xmm2, %xmm3   #        * x[j]
        vaddsd  %xmm3, %xmm4, %xmm4
        inc     %r11
        jmp     .L3t
.L3red:                                 # horizontal sum of the 4 lanes
        vextractf128 $1, %ymm5, %xmm2   # {p2, p3}
        vaddpd   %xmm5, %xmm2, %xmm2    # {p0+p2, p1+p3}
        vpermilpd $1, %xmm2, %xmm3      # {p1+p3, p0+p2}
        vaddsd   %xmm3, %xmm2, %xmm2    # (p0+p2)+(p1+p3)
        vaddsd   %xmm4, %xmm2, %xmm2    # + tail terms
        vaddsd   (%r14), %xmm2, %xmm2   # + w[i]
        vmovsd   %xmm2, (%r14)
        lea     (%r10,%rdi,8), %r10     # next row of A
        add     $8, %r14                # ++w
        cmp     %rax, %r14
        jb      .L3row

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   gemver, .-gemver
        .section .note.GNU-stack,"",@progbits
