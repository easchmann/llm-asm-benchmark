# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E = A * B   (ni x nk) * (nk x nj) -> ni x nj
# F = C * D   (nj x nm) * (nm x nl) -> nj x nl
# G = E * F   (ni x nj) * (nj x nl) -> ni x nl
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses SSE2 only; no calls outside this object.
#
# Stack argument offsets (stack args are 7th..12th parameters):
# at entry: ret addr at 0(%rsp), stack args start at 8(%rsp).
# after 6 pushes (48) + subq $8 (56 total): first stack arg at 64(%rsp).
#   64: A   72: B   80: F   88: C   96: D   104: G

    .text
    .globl mm3
    .p2align 4
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp            # keep rsp 16-byte aligned

    movq  %rcx, %rbx          # nl
    movq  %r8,  %rbp          # nm
    movq  %rsi, %r12          # nj
    movq  %rdi, %r13          # ni
    movq  %r9,  %r14          # E

    # ---------- E = A * B :  m=ni, k=nk, n=nj, A, B, C=E ----------
    # helper expects rdi=m, rsi=k, rdx=n:  currently rdi=ni, rsi=nj, rdx=nk
    movq  %rdx, %rsi          # k = nk
    movq  %r12, %rdx          # n = nj
    movq  64(%rsp), %rcx      # A
    movq  72(%rsp), %r8       # B
    # r9=E already in place
    call  .Lmm

    # ---------- F = C * D :  m=nj, k=nm, n=nl, A=C, B=D, C=F ----------
    movq  %r12, %rdi          # nj
    movq  %rbp, %rsi          # nm
    movq  %rbx, %rdx          # nl
    movq  88(%rsp), %rcx      # C
    movq  96(%rsp), %r8       # D
    movq  80(%rsp), %r9       # F
    call  .Lmm

    # ---------- G = E * F :  m=ni, k=nj, n=nl, A=E, B=F, C=G ----------
    movq  %r13, %rdi          # ni
    movq  %r12, %rsi          # nj
    movq  %rbx, %rdx          # nl
    movq  %r14, %rcx          # E
    movq  80(%rsp), %r8       # F
    movq  104(%rsp), %r9      # G
    call  .Lmm

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

# ---------------------------------------------------------------------------
# Internal helper: C = A * B
# Args: rdi=m, rsi=k, rdx=n, rcx=A (m x k), r8=B (k x n), r9=C (m x n)
# Row-major, element (i,j) of an n-col matrix at 8*(i*n + j).
# Algorithm (rows of C, vectorized over columns):
#   for each row i:
#     zero C row
#     for k2 in 0..k-1:
#       a = A[i][k2]
#       for j: C[i][j] += a * B[k2][j]
# Pointer notes after the k loop:
# r13 (A row pointer) advanced k*8 per row == exactly one A row, so it
# already points at the next row when the k loop ends.
# r14 (B pointer) advanced k*n*8 per row and is reset by subtraction.
# r15 (C row pointer) advanced n*8 per row == exactly one C row.
# ---------------------------------------------------------------------------
    .p2align 4
.Lmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx          # m (row counter)
    movq  %rsi, %rbp          # k
    movq  %rdx, %r12          # n
    movq  %rcx, %r13          # current row of A
    movq  %r8,  %r14          # B base
    movq  %r9,  %r15          # current row of C

.Lmm_i:
    # r10 = start of current C row
    movq  %r15, %r10
    # ---- zero n doubles of the C row (r15 advances to next row) ----
    movq  %r12, %rax
    xorps %xmm0, %xmm0
.Lmm_z2:
    cmpq  $2, %rax
    jl    .Lmm_z1
    movupd %xmm0, (%r15)
    addq  $16, %r15
    subq  $2, %rax
    jmp   .Lmm_z2
.Lmm_z1:
    testq %rax, %rax
    jz    .Lmm_zd
    movsd %xmm0, (%r15)
    addq  $8, %r15
.Lmm_zd:
    # ---- accumulate over k ----
    movq  %rbp, %rcx          # k counter
.Lmm_k:
    movsd (%r13), %xmm1       # a = A[i][kk]
    unpcklpd %xmm1, %xmm1     # broadcast a
    movq  %r10, %rdx          # pointer into C row
    movq  %r14, %r11          # pointer into B row
    movq  %r12, %rax          # j counter
.Lmm_j:
    cmpq  $2, %rax
    jl    .Lmm_jt
    movupd (%rdx), %xmm2
    movupd (%r11), %xmm3
    mulpd  %xmm1, %xmm3
    addpd  %xmm3, %xmm2
    movupd %xmm2, (%rdx)
    addq  $16, %rdx
    addq  $16, %r11
    subq  $2, %rax
    jmp   .Lmm_j
.Lmm_jt:
    testq %rax, %rax
    jz    .Lmm_jd
    movsd (%rdx), %xmm2
    movsd (%r11), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rdx)
    addq  $8, %rdx
    addq  $8, %r11
    decq  %rax
    jmp   .Lmm_jt
.Lmm_jd:
    addq  $8, %r13                       # next A element in row
    leaq  (%r14,%r12,8), %r14            # next B row
    decq  %rcx
    jnz   .Lmm_k

    # reset r14 to B base: r14 - k*n*8
    movq  %rbp, %rax
    imulq %r12, %rax
    shlq  $3, %rax
    subq  %rax, %r14
    decq  %rbx
    jnz   .Lmm_i

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
