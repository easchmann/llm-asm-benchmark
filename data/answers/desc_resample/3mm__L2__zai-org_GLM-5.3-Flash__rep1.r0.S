# mm3.S — G = (A·B)·(C·D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E (ni x nj) receives A·B, F (nj x nl) receives C·D, then G (ni x nl) = E·F.
#
# Strategy for all three products: rank-1 update / saxpy formulation with the
# loop over the shared ("middle") dimension outside and a vectorized loop over
# the row of the destination, using a broadcast scalar:
#   E[i][*] += A[i][k] * B[k][*]   for each i, k
#   F[j][*] += C[j][m] * D[m][*]   for each j, m
#   G[i][*] += E[i][j] * F[j][*]   for each i, j

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# Macro: vector axpy.  dst row += alpha * src row, count doubles.
#   \DST – GPR holding destination pointer (advanced by the macro, caller resets)
#   \SRC – GPR holding source pointer (advanced by the macro, caller resets)
#   \CNT – GPR holding element count (clobbered)
#   alpha must be preloaded in %ymm0 (all lanes). Clobbers %ymm1, %ymm2.
# ---------------------------------------------------------------------------
.macro AXPY DST, SRC, CNT, L
\L\()_v:
    cmp     $4, \CNT
    jb      \L\()_s
\L\()_l:
    vmovupd (\SRC), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (\DST), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (\DST)
    add     $32, \DST
    add     $32, \SRC
    sub     $4, \CNT
    jae     \L\()_l
\L\()_s:
    test    \CNT, \CNT
    je      \L\()_d
\L\()_sl:
    vmovsd  (\SRC), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (\DST), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (\DST)
    add     $8, \DST
    add     $8, \SRC
    dec     \CNT
    jnz     \L\()_sl
\L\()_d:
.endm

# ---------------------------------------------------------------------------
# Macro: zero \CNT doubles at \DST (pointer advanced, caller resets).
# Clobbers %ymm3.
# ---------------------------------------------------------------------------
.macro ZERO DST, CNT, L
    vxorpd  %xmm3, %xmm3, %xmm3
\L\()_v:
    cmp     $4, \CNT
    jb      \L\()_s
\L\()_l:
    vmovupd %ymm3, (\DST)
    add     $32, \DST
    sub     $4, \CNT
    jae     \L\()_l
\L\()_s:
    test    \CNT, \CNT
    je      \L\()_d
\L\()_sl:
    vmovsd  %xmm3, (\DST)
    add     $8, \DST
    dec     \CNT
    jnz     \L\()_sl
\L\()_d:
.endm

mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp               # local slots: (%rsp)=E, 8=ni, 16=nj

    #.save dimension values in callee-saved regs
    mov     %rdi, %rbx              # rbx = ni
    mov     %rsi, %r12              # r12 = nj
    mov     %rdx, %r13              # r13 = nk
    mov     %rcx, %r14              # r14 = nl
    mov     %r8,  %r15              # r15 = nm
    mov     %r9,  (%rsp)            # E
    mov     %rdi, 8(%rsp)           # ni  (stack copy, rbx is consumed in loops)
    mov     %rsi, 16(%rsp)          # nj  (stack copy)

# ===================== Phase 1: E = A * B  (ni x nj) =====================
    mov     (%rsp), %r9             # r9 = running E row pointer
    mov     16(%rbp), %rsi          # rsi = A (consumed sequentially)
    mov     24(%rbp), %rdi          # rdi = B base
.Lp1_i:
    mov     %r12, %rcx              # nj
    mov     %r9, %r10
    ZERO    %r10, %rcx, .Lz1
    mov     %r13, %rdx              # k counter = nk
.Lp1_k:
    vbroadcastsd (%rsi), %ymm0     # alpha = A[i][k]
    # B row pointer: B + k*nj
    mov     %r13, %rax
    sub     %rdx, %rax              # k = nk - remaining
    imul    %r12, %rax
    shl     $3, %rax
    mov     %rdi, %r11
    add     %rax, %r11
    mov     %r12, %rcx              # nj
    mov     %r9, %r10               # E row i
    AXPY    %r10, %r11, %rcx, .Lp1
    add     $8, %rsi                # next A element
    dec     %rdx
    jnz     .Lp1_k
    mov     %r12, %rax
    shl     $3, %rax
    add     %rax, %r9               # advance E row pointer by nj
    dec     %rbx
    jnz     .Lp1_i

# ===================== Phase 2: F = C * D  (nj x nl) =====================
    mov     32(%rbp), %r9           # r9 = running F row pointer
    mov     40(%rbp), %rsi          # rsi = C (consumed sequentially)
    mov     48(%rbp), %rdi          # rdi = D base
.Lp2_j:
    mov     %r14, %rcx              # nl
    mov     %r9, %r10
    ZERO    %r10, %rcx, .Lz2
    mov     %r15, %rdx              # m counter = nm
.Lp2_m:
    vbroadcastsd (%rsi), %ymm0     # alpha = C[j][m]
    # D row pointer: D + m*nl
    mov     %r15, %rax
    sub     %rdx, %rax              # m = nm - remaining
    imul    %r14, %rax
    shl     $3, %rax
    mov     %rdi, %r11
    add     %rax, %r11
    mov     %r14, %rcx              # nl
    mov     %r9, %r10               # F row j
    AXPY    %r10, %r11, %rcx, .Lp2
    add     $8, %rsi                # next C element
    dec     %rdx
    jnz     .Lp2_m
    mov     %r14, %rax
    shl     $3, %rax
    add     %rax, %r9               # advance F row pointer by nl
    dec     %r12
    jnz     .Lp2_j

    # restore ni, nj (consumed in phases 1 and 2)
    mov     8(%rsp), %rbx           # ni
    mov     16(%rsp), %r12          # nj

# ===================== Phase 3: G = E * F  (ni x nl) =====================
    mov     56(%rbp), %r9           # r9 = running G row pointer
    mov     (%rsp), %rsi            # rsi = E (consumed sequentially)
.Lp3_i:
    mov     %r14, %rcx              # nl
    mov     %r9, %r10
    ZERO    %r10, %rcx, .Lz3
    mov     32(%rbp), %rdi          # rdi = F base (reset each output row)
    mov     %r12, %rdx              # j counter = nj
.Lp3_j:
    vbroadcastsd (%rsi), %ymm0     # alpha = E[i][j]
    mov     %rdi, %r11              # F row j (advance by nl each j)
    mov     %r14, %rcx              # nl
    mov     %r9, %r10               # G row i
    AXPY    %r10, %r11, %rcx, .Lp3
    add     $8, %rsi                # next E element
    mov     %r14, %rcx
    shl     $3, %rcx
    add     %rcx, %rdi              # advance F row pointer by nl
    dec     %rdx
    jnz     .Lp3_j
    mov     %r14, %rcx
    shl     $3, %rcx
    add     %rcx, %r9               # advance G row pointer by nl
    dec     %rbx
    jnz     .Lp3_i

    vzeroupper
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, . - mm3
