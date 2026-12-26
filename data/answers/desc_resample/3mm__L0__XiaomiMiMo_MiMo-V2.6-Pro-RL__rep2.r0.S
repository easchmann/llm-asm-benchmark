# mm3 -- three chained matrix multiplications
#
#   E = A * B     (ni x nk) * (nk x nj)   -> ni x nj
#   F = C * D     (nj x nm) * (nm x nl)   -> nj x nl
#   G = E * F     (ni x nj) * (nj x nl)   -> ni x nl
#
#   All matrices are stored row-major (element (i,j) of a matrix with
#   c columns lives at index i*c + j).  Only G is meaningful on output.
#
#   Kernel used for each product,  Y[p x q] = X[p x r] * Z[r x q] :
#   for every output row i, the row of Y is accumulated in ymm registers
#   for a group of columns at a time, over k = 0 .. r-1 in order, so the
#   floating point summation order is identical to the C reference.
#   Inner k is unrolled by 4 with AVX2 4-wide (32 byte) vector ops.

        .text
        .globl  mm3
        .type   mm3, @function

# -----------------------------------------------------------------------
# CHUNK4 : Y[i][j .. j+3] = sum_k X[i][k] * Z[k][j .. j+3]
#   in  : %rax -> Y[i][j] , %rbx -> Z[0][j] , %r8 -> X[i][0]
#         %r11 = 8Q (row stride of Y and Z)
#         %r12 = 3*8Q , %r13 = 4*8Q , %r15 = 8R (row stride of X)
#   out : %rax += 32 , %rbx += 32
#   clobbers : %rcx %rdx %rdi %ymm0 %ymm1 %ymm2
# -----------------------------------------------------------------------
        .macro  CHUNK4
        vxorps  %ymm0, %ymm0, %ymm0
        movq    %r8,    %rcx            # xp = X[i][0]
        movq    %rbx,   %rdx            # zp = Z[0][j]
        movq    %r15,   %rdi
        shrq    $5,     %rdi            # R >> 2  groups of 4 k
        jz      2f
        .p2align 4
1:
        vbroadcastsd    0(%rcx),        %ymm1
        vmovupd         0(%rdx),        %ymm2
        vmulpd          %ymm2, %ymm1,   %ymm2
        vaddpd          %ymm2, %ymm0,   %ymm0

        vbroadcastsd    8(%rcx),        %ymm1
        vmovupd         0(%rdx,%r11,1), %ymm2
        vmulpd          %ymm2, %ymm1,   %ymm2
        vaddpd          %ymm2, %ymm0,   %ymm0

        vbroadcastsd    16(%rcx),       %ymm1
        vmovupd         0(%rdx,%r11,2), %ymm2
        vmulpd          %ymm2, %ymm1,   %ymm2
        vaddpd          %ymm2, %ymm0,   %ymm0

        vbroadcastsd    24(%rcx),       %ymm1
        vmovupd         0(%rdx,%r12,1), %ymm2
        vmulpd          %ymm2, %ymm1,   %ymm2
        vaddpd          %ymm2, %ymm0,   %ymm0

        addq    %r13, %rdx              # zp += 4*(8Q)
        addq    $32,  %rcx              # xp += 4 doubles
        decq    %rdi
        jnz     1b
2:
        movq    %r15, %rdi
        shrq    $3,   %rdi              # R
        andq    $3,   %rdi              # R & 3  remaining k
        jz      4f
        .p2align 4
3:
        vbroadcastsd    0(%rcx),        %ymm1
        vmovupd         0(%rdx),        %ymm2
        vmulpd          %ymm2, %ymm1,   %ymm2
        vaddpd          %ymm2, %ymm0,   %ymm0
        addq    %r11, %rdx
        addq    $8,   %rcx
        decq    %rdi
        jnz     3b
4:
        vmovupd %ymm0, 0(%rax)          # store 4 columns
        addq    $32,  %rax
        addq    $32,  %rbx
        .endm

# -----------------------------------------------------------------------
# CHUNK8 : Y[i][j .. j+7] (two vector chunks) with two accumulators
#   in  : %rax -> Y[i][j] , %rbx -> Z[0][j] , %r8 -> X[i][0]
#   out : %rax += 64 , %rbx += 64
#   clobbers : %rcx %rdx %rdi %ymm0 %ymm1 %ymm2 %ymm3 %ymm6
# -----------------------------------------------------------------------
        .macro  CHUNK8
        vxorps  %ymm0, %ymm0, %ymm0
        vxorps  %ymm6, %ymm6, %ymm6
        movq    %r8,    %rcx
        movq    %rbx,   %rdx
        movq    %r15,   %rdi
        shrq    $5,     %rdi
        jz      2f
        .p2align 4
1:
        vbroadcastsd    0(%rcx),          %ymm1
        vmovupd         0(%rdx),          %ymm2
        vmovupd         32(%rdx),         %ymm3
        vmulpd          %ymm2,  %ymm1,    %ymm2
        vmulpd          %ymm3,  %ymm1,    %ymm3
        vaddpd          %ymm2,  %ymm0,    %ymm0
        vaddpd          %ymm3,  %ymm6,    %ymm6

        vbroadcastsd    8(%rcx),          %ymm1
        vmovupd         0(%rdx,%r11,1),   %ymm2
        vmovupd         32(%rdx,%r11,1),  %ymm3
        vmulpd          %ymm2,  %ymm1,    %ymm2
        vmulpd          %ymm3,  %ymm1,    %ymm3
        vaddpd          %ymm2,  %ymm0,    %ymm0
        vaddpd          %ymm3,  %ymm6,    %ymm6

        vbroadcastsd    16(%rcx),         %ymm1
        vmovupd         0(%rdx,%r11,2),   %ymm2
        vmovupd         32(%rdx,%r11,2),  %ymm3
        vmulpd          %ymm2,  %ymm1,    %ymm2
        vmulpd          %ymm3,  %ymm1,    %ymm3
        vaddpd          %ymm2,  %ymm0,    %ymm0
        vaddpd          %ymm3,  %ymm6,    %ymm6

        vbroadcastsd    24(%rcx),         %ymm1
        vmovupd         0(%rdx,%r12,1),   %ymm2
        vmovupd         32(%rdx,%r12,1),  %ymm3
        vmulpd          %ymm2,  %ymm1,    %ymm2
        vmulpd          %ymm3,  %ymm1,    %ymm3
        vaddpd          %ymm2,  %ymm0,    %ymm0
        vaddpd          %ymm3,  %ymm6,    %ymm6

        addq    %r13, %rdx
        addq    $32,  %rcx
        decq    %rdi
        jnz     1b
2:
        movq    %r15, %rdi
        shrq    $3,   %rdi
        andq    $3,   %rdi
        jz      4f
        .p2align 4
3:
        vbroadcastsd    0(%rcx),        %ymm1
        vmovupd         0(%rdx),        %ymm2
        vmovupd         32(%rdx),       %ymm3
        vmulpd          %ymm2, %ymm1,   %ymm2
        vmulpd          %ymm3, %ymm1,   %ymm3
        vaddpd          %ymm2, %ymm0,   %ymm0
        vaddpd          %ymm3, %ymm6,   %ymm6
        addq    %r11, %rdx
        addq    $8,   %rcx
        decq    %rdi
        jnz     3b
4:
        vmovupd %ymm0, 0(%rax)
        vmovupd %ymm6, 32(%rax)
        addq    $64,  %rax
        addq    $64,  %rbx
        .endm

# -----------------------------------------------------------------------
# CHUNKTAIL : remaining 1..3 columns of the row, scalar (always safe)
#   in  : %rax -> Y[i][j] , %rbx -> Z[0][j] , %r8 -> X[i][0]
#   out : %rax += 8*(Q&3) , %rbx += 8*(Q&3)
#   clobbers : %rcx %rdx %rsi %rdi %xmm0 %xmm1
# -----------------------------------------------------------------------
        .macro  CHUNKTAIL
        movq    %r11, %rdi
        shrq    $3,   %rdi              # Q
        andq    $3,   %rdi              # Q & 3  tail columns
        jz      2f
1:
        vxorps  %xmm0, %xmm0, %xmm0
        movq    %r8,   %rcx             # xp = X[i][0]
        movq    %rbx,  %rdx             # zp = Z[0][j]
        movq    %r15,  %rsi
        shrq    $3,     %rsi            # R (>= 1)
        .p2align 4
3:
        movsd   0(%rcx),%xmm1
        mulsd   0(%rdx),%xmm1
        addsd   %xmm1,  %xmm0
        addq    $8,     %rcx
        addq    %r11,   %rdx
        decq    %rsi
        jnz     3b
        movsd   %xmm0, 0(%rax)
        addq    $8,    %rax
        addq    $8,    %rbx
        decq    %rdi
        jnz     1b
2:
        .endm

# -----------------------------------------------------------------------
# MATMUL : Y[P x Q] = X[P x R] * Z[R x Q]   (row-major)
#   \id        : unique suffix for labels
#   \Pcnt,\Rcnt,\Qcnt : memory operands holding rows, inner, columns
#   \Xbase,\Zbase,\Ybase: memory operands holding the three pointers
# -----------------------------------------------------------------------
        .macro  MATMUL id, Pcnt, Rcnt, Qcnt, Xbase, Zbase, Ybase
        movq    \Pcnt, %r14             # rows left
        movq    \Rcnt, %r15
        shlq    $3,    %r15             # r15 = 8R  (X row stride)
        movq    \Qcnt, %r11
        shlq    $3,    %r11             # r11 = 8Q  (Y/Z row stride)
        leaq    (%r11,%r11,1), %r13     # 2*8Q
        leaq    (%r13,%r11,1), %r12     # 3*8Q
        leaq    (%r13,%r13,1), %r13     # 4*8Q
        movq    \Xbase, %r8             # xrow
        movq    \Zbase, %r10            # Z base
        movq    \Ybase, %r9             # yrow
Lmrow\id:
        movq    %r9,  %rax              # output pointer
        movq    %r10, %rbx              # Z column pointer (row 0)
        movq    %r11, %rsi
        shrq    $5,   %rsi              # Q >> 2  (full 4-column chunks)
        testq   $1,   %rsi              # odd number of 4-column chunks ?
        jz      Lmc\id
        CHUNK4                          # do one 4-column chunk
Lmc\id:
        shrq    $1,   %rsi              # number of 8-column chunks
        jz      Lmt\id
        .p2align 4
Lmp\id:
        CHUNK8
        decq    %rsi
        jnz     Lmp\id
Lmt\id:
        CHUNKTAIL                       # 1..3 remaining columns
        addq    %r11, %r9               # next row of Y
        addq    %r15, %r8               # next row of X
        decq    %r14
        jnz     Lmrow\id
        .endm

# =======================================================================
        .p2align 4
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $80, %rsp               # scratch (kept below the pushes)

        movq    %rdi, -48(%rbp)         # ni
        movq    %rsi, -56(%rbp)         # nj
        movq    %rdx, -64(%rbp)         # nk
        movq    %rcx, -72(%rbp)         # nl
        movq    %r8,  -80(%rbp)         # nm
        movq    %r9,  -88(%rbp)         # E

        # ---- E = A * B :  rows=ni, inner=nk, cols=nj  -----------------
        MATMUL  1, -48(%rbp), -64(%rbp), -56(%rbp), \
                     16(%rbp), 24(%rbp), -88(%rbp)

        # ---- F = C * D :  rows=nj, inner=nm, cols=nl  -----------------
        MATMUL  2, -56(%rbp), -80(%rbp), -72(%rbp), \
                     40(%rbp), 48(%rbp),  32(%rbp)

        # ---- G = E * F :  rows=ni, inner=nj, cols=nl  -----------------
        MATMUL  3, -48(%rbp), -56(%rbp), -72(%rbp), \
                    -88(%rbp), 32(%rbp),  56(%rbp)

        vzeroupper
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
