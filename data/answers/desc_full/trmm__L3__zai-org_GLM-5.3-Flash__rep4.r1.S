# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B := alpha * A^T * B where A is an m x m unit lower triangular
# matrix and B is an m x n matrix, both row-major. Only the strictly lower
# part of A (entries A(k,i) with k > i) is read.
#
# Method:
#   1. Scale every element of B by alpha (diagonal of A^T contributes alpha*B_i).
#   2. For k = 1 .. m-1, for i = 0 .. k-1:  row_i(B) += A(k,i) * row_k(B)
#      (k ascending guarantees row_k is still the (already alpha-scaled)
#      original row when used as a source at step k).
#
# Register usage:
#   r12 = m, r13 = rowbytes (8*n), r14 = A, r15 = B, rbp = k
#   per k: r10 = &row_k(B), r8 = &A(k,0); per i: rax = &row_i(B), rbx = offset,
#   rdx = vectorized byte count; ymm0 = A(k,i) broadcast, ymm4 = alpha.

    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4

trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %r15              # B
    shl     $3, %r13                # rowbytes = 8*n

    # ---------------- prescale: B *= alpha ----------------
    mov     %r12, %rax
    imul    %r13, %rax              # total bytes = m * 8 * n
    mov     %rax, %r9
    and     $-32, %r9               # bytes handled 4-doubles-at-a-time
    mov     %r15, %rsi              # running pointer
    lea     (%r15,%r9), %rdx        # end of vectorized region
    vbroadcastsd %xmm0, %ymm4       # alpha in all lanes
.Lps_vec:
    cmp     %rdx, %rsi
    jae     .Lps_tail
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    jmp     .Lps_vec
.Lps_tail:
    lea     (%r15,%rax), %rdx       # true end of B
.Lps_tloop:
    cmp     %rdx, %rsi
    jae     .Lps_done
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    jmp     .Lps_tloop
.Lps_done:

    # ---------------- triangular update ----------------
    mov     $1, %rbp                # k = 1
.Lkloop:
    cmp     %r12, %rbp
    jge     .Ldone

    # r10 = &B[k*n]  (source row for this k)
    mov     %rbp, %r10
    imul    %r13, %r10
    add     %r15, %r10

    # r8 = &A[k*m]   (A(k,i) for i = 0..k-1, contiguous)
    mov     %rbp, %rax
    imul    %r12, %rax
    shl     $3, %rax
    add     %r14, %rax
    mov     %rax, %r8

    mov     %r15, %rax              # rax = &row_i(B), starting at row 0
.Liloop:
    cmp     %r10, %rax              # i < k ?
    jae     .Lkend

    vbroadcastsd (%r8), %ymm0       # c = A(k,i) in all lanes
    add     $8, %r8

    # vectorized: row_i[0..V) += c * row_k[0..V), 4 doubles per iteration
    mov     %r13, %rdx
    and     $-32, %rdx              # fully vectorized byte count
    xor     %ebx, %ebx
.Ljvec:
    cmp     %rdx, %rbx
    jae     .Ljtail
    vmovupd (%r10,%rbx), %ymm1      # B(k, j..j+3)   <- source row k
    vmulpd  %ymm0, %ymm1, %ymm1     # c * B(k, j..j+3)
    vaddpd  (%rax,%rbx), %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%rbx)
    add     $32, %rbx
    jmp     .Ljvec

    # scalar tail (up to 3 doubles)
.Ljtail:
    cmp     %r13, %rbx
    jae     .Linext
    vmovsd  (%r10,%rbx), %xmm1      # B(k, j)
    vmulsd  %xmm0, %xmm1, %xmm1     # c * B(k, j)
    vaddsd  (%rax,%rbx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rbx)
    add     $8, %rbx
    jmp     .Ljtail

.Linext:
    add     %r13, %rax              # advance to next row of B
    jmp     .Liloop

.Lkend:
    inc     %rbp
    jmp     .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmm, .-trmm
