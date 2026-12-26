# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes:
#   E = A(ni x nk) * B(nk x nj)
#   F = C(nj x nm) * D(nm x nl)
#   G = E(ni x nj) * F(nj x nl)
#
# Uses an internal routine that performs a generic
#   OUT(m x n) = LHS(m x k) * RHS(k x n)   (row-major, lda=k, ldb=ldc=n)
# with AVX (4-wide double) inner loops and scalar tails.
# No FMA contraction is used, so each output element is summed over k
# in exactly the same order (mul then add) as the reference C loops.

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Keep the sizes in callee-saved registers (mmcore preserves them).
    mov     %rdi, %rbx          # ni
    mov     %rsi, %r12          # nj
    mov     %rdx, %r13          # nk
    mov     %rcx, %r14          # nl
    mov     %r8,  %r15          # nm

    # E[r9] = A * B   (m=ni, n=nj, k=nk)
    push    %r9                 # save E pointer across the calls
    mov     %rbx, %rdi          # m = ni
    mov     %r12, %rsi          # n = nj
    mov     %r13, %rdx          # k = nk
    mov     %r9,  %rcx          # OUT = E
    mov     16(%rbp), %r8       # LHS = A   (arg 7)
    mov     24(%rbp), %r9       # RHS = B   (arg 8)
    call    mmcore

    # F = C * D       (m=nj, n=nl, k=nm)
    mov     %r12, %rdi          # m = nj
    mov     %r14, %rsi          # n = nl
    mov     %r15, %rdx          # k = nm
    mov     32(%rbp), %rcx      # OUT = F   (arg 9)
    mov     40(%rbp), %r8       # LHS = C   (arg 10)
    mov     48(%rbp), %r9       # RHS = D   (arg 11)
    call    mmcore

    # G = E * F       (m=ni, n=nl, k=nj)
    mov     %rbx, %rdi          # m = ni
    mov     %r14, %rsi          # n = nl
    mov     %r12, %rdx          # k = nj
    mov     56(%rbp), %rcx      # OUT = G   (arg 12)
    mov     (%rsp), %r8         # LHS = E
    add     $8, %rsp
    mov     32(%rbp), %r9       # RHS = F
    call    mmcore

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------------------
# mmcore: OUT(m x n) = LHS(m x k) * RHS(k x n), all row-major doubles.
#   rdi = m, rsi = n, rdx = k, rcx = OUT, r8 = LHS, r9 = RHS
# Result is accumulated in registers, so OUT is fully written
# (initial contents irrelevant).
# ---------------------------------------------------------------------------
mmcore:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r14

    mov     %r8,  %rax          # rax = current LHS row (A[i* k], 8B elems)
    mov     %rcx, %rbp          # rbp = current OUT row (C[i* n])
    mov     %rsi, %r12
    shl     $3, %r12            # r12 = n*8  (RHS row stride in bytes)
    mov     %rsi, %rbx
    and     $-4, %rbx           # rbx = n & ~3  (vector part bound)

.Lrow_loop:
    xor     %r14, %r14          # j = 0

.Ljvec:
    cmp     %rbx, %r14          # vector loop: j < n4
    jae     .Ljtail
    lea     (%r9,%r14,8), %r11  # r11 = &RHS[0 * n + j]
    vxorpd  %ymm0, %ymm0, %ymm0 # zero accumulator (4 doubles)
    xor     %ecx, %ecx          # kk = 0
.Lkvec:
    vbroadcastsd (%rax,%rcx,8), %ymm1   # LHS[kk]
    vmovupd (%r11), %ymm2              # RHS[kk][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r12, %r11                 # next RHS row
    inc     %rcx
    cmp     %rdx, %rcx
    jb      .Lkvec
    vmovupd %ymm0, (%rbp,%r14,8)       # store OUT[j..j+3]
    add     $4, %r14
    jmp     .Ljvec

.Ljtail:
    cmp     %rsi, %r14          # scalar tail: j < n
    jae     .Lnextrow
    lea     (%r9,%r14,8), %r11  # r11 = &RHS[0 * n + j]
    vxorpd  %xmm3, %xmm3, %xmm3 # zero scalar accumulator
    xor     %ecx, %ecx          # kk = 0
.Lkscal:
    vmovsd  (%rax,%rcx,8), %xmm4       # LHS[kk]
    vmulsd  (%r11), %xmm4, %xmm4       # * RHS[kk][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    add     %r12, %r11
    inc     %rcx
    cmp     %rdx, %rcx
    jb      .Lkscal
    vmovsd  %xmm3, (%rbp,%r14,8)       # store OUT[j]
    inc     %r14
    jmp     .Ljtail

.Lnextrow:
    lea     (%rax,%rdx,8), %rax  # advance LHS row pointer by k*8
    lea     (%rbp,%rsi,8), %rbp  # advance OUT row pointer by n*8
    dec     %rdi                 # --i
    jnz     .Lrow_loop

    pop     %r14
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
