# mm3.S — GNU assembler, AT&T syntax, x86-64 System V Linux
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes:  E = A * B   (ni x nk) * (nk x nj)
#            F = C * D   (nj x nm) * (nm x nl)
#            G = E * F   (ni x nj) * (nj x nl)
#
# All matrices are row-major doubles.

    .text
    .globl  mm3
    .type   mm3, @function

# ---------------------------------------------------------------------------
# MATMUL rows, cols, K, M, P, Q
#
#   M[i][j] = 0 initially, then M[i][j] += P[i][k] * Q[k][j] for k = 0..K-1
#
#   P is (rows x K) row-major, Q is (K x cols) row-major, M is (rows x cols).
#
#   Register usage inside the macro:
#     r14 = remaining row count (i)
#     r15 = cols
#     rbx = K
#     r10 = current row pointer of M
#     r11 = current row pointer of P
#     r12 = base pointer of Q
#     r13 = k counter
#     rax = j counter
#     rcx = scratch (loop bound computation)
#   Scalar/vector registers: ymm0 zero, ymm1/xmm1 broadcast P[i][k],
#                            ymm2/xmm2 scratch.
#   Numeric local labels (1..9) are reused safely in each expansion.
# ---------------------------------------------------------------------------
.macro MATMUL rows, cols, kk, M, P, Q
    mov     \rows, %r14                 # rows counter
    mov     \cols, %r15                 # number of columns of M / Q
    mov     \kk, %rbx                   # reduction length K
    mov     \M, %r10                    # current M row pointer
    mov     \P, %r11                    # current P row pointer
    mov     \Q, %r12                    # Q base pointer

1:                                      # ---- i loop ----
    vxorpd  %ymm0, %ymm0, %ymm0         # zero vector
    xor     %eax, %eax                  # j = 0

3:                                      # zero M row, 4 doubles at a time
    mov     %r15, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jb      4f
    vmovupd %ymm0, (%r10,%rax,8)
    add     $4, %rax
    jmp     3b
4:                                      # zero remaining 0..3 doubles
    cmp     %r15, %rax
    jae     5f
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rax
    jmp     4b

5:                                      # ---- k loop ----
    xor     %r13d, %r13d                # k = 0
2:  cmp     %rbx, %r13
    jae     6f
    vbroadcastsd (%r11,%r13,8), %ymm1  # ymm1 = P[i][k], x1 low lane too
    xor     %eax, %eax                  # j = 0

7:                                      # main vector loop: 4 doubles
    mov     %r15, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jb      8f
    vmovupd (%r12,%rax,8), %ymm2        # Q[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # * P[i][k]
    vmovupd (%r10,%rax,8), %ymm3        # M[i][j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2         # accumulate
    vmovupd %ymm2, (%r10,%rax,8)
    add     $4, %rax
    jmp     7b
8:                                      # scalar tail (1..3 doubles)
    cmp     %r15, %rax
    jae     9f
    vmovsd  (%r12,%rax,8), %xmm2        # Q[k][j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r10,%rax,8), %xmm3        # M[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax,8)
    inc     %rax
    jmp     8b

9:  inc     %r13
    jmp     2b

6:                                      # advance row pointers
    lea     (%r11,%rbx,8), %r11         # P row: += K * 8 bytes
    lea     (%r10,%r15,8), %r10         # M row: += cols * 8 bytes
    dec     %r14
    jne     1b
.endm

# ---------------------------------------------------------------------------
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp                   # locals for the dimension arguments

    # Save dimensions so they survive across the three invocations.
    # rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    # stack: A=16(%rbp) B=24(%rbp) F=32(%rbp) C=40(%rbp) D=48(%rbp) G=56(%rbp)
    mov     %rdi, -8(%rbp)              # ni
    mov     %rsi, -16(%rbp)             # nj
    mov     %rdx, -24(%rbp)             # nk
    mov     %rcx, -32(%rbp)             # nl
    mov     %r8,  -40(%rbp)             # nm

    # E (ni x nj) = A (ni x nk) * B (nk x nj)
    MATMUL  -8(%rbp), -16(%rbp), -24(%rbp), %r9, 16(%rbp), 24(%rbp)

    # F (nj x nl) = C (nj x nm) * D (nm x nl)
    MATMUL  -16(%rbp), -32(%rbp), -40(%rbp), 32(%rbp), 40(%rbp), 48(%rbp)

    # G (ni x nl) = E (ni x nj) * F (nj x nl)
    MATMUL  -8(%rbp), -32(%rbp), -16(%rbp), 56(%rbp), %r9, 32(%rbp)

    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm3, .-mm3
