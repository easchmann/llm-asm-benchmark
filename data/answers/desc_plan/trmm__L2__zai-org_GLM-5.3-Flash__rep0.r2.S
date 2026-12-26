# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B = alpha * A^T * B in place, where A is m x m unit lower
# triangular (unit diagonal, only strictly lower part read) and B is
# m x n, both row-major.
#
# Result row i of B:
#   B_new(i,:) = alpha * ( B_old(i,:) + sum_{k=i+1..m-1} A(k,i) * B_old(k,:) )
#
# Rows are processed in ascending order i = 0 .. m-1 so that when row i
# is updated, rows k > i still hold their original values.
#
# GNU as, AT&T syntax, System V x86-64. Uses AVX/AVX2 (256-bit FP),
# no AVX-512, no FMA, no calls.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # System V entry: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov     %rdx, %rbx              # rbx = A
    mov     %rcx, %r15              # r15 = B
    mov     %rdi, %r12              # r12 = m

    # ymm0 = alpha in all 4 lanes. Only the low 64 bits of xmm0 are
    # defined on entry; the rest is garbage, so it MUST be broadcast
    # before any vector multiply uses ymm0. The low 64 bits of ymm0
    # still equal alpha, so xmm0 keeps working as scalar alpha.
    vbroadcastsd %xmm0, %ymm0

    # rdi = B + m*n*8  (sentinel: one past the end of B)
    mov     %rdi, %rax
    imul    %rsi, %rax              # rax = m*n
    lea     (%r15,%rax,8), %rdi

    mov     %rsi, %r14
    shl     $3, %r14                # r14 = n*8 (row stride of B in bytes)

    mov     %r12, %rdx
    shl     $3, %rdx                # rdx = m*8 (row stride of A in bytes)

    lea     (%rbx,%rdx), %r10       # r10 = A + m*8 = &A(1,0): start of the
                                    # column of A used by outer iteration i=0
    mov     %r15, %r13              # r13 = &B(0,0)
    mov     %r12, %rsi              # rsi = outer loop counter = m

.Louter:                            # one iteration per row i
    lea     (%r13,%r14), %rcx       # rcx = end of row i of B
    lea     -32(%rcx), %r11         # r11 = vector bound (start of last full
                                    # 4-double block, valid if r8 <= r11)

    # rax = &A(i+1, i): first A element read in this outer iteration.
    # r10 is the per-outer-iteration anchor (advanced once per i below),
    # rax is the per-k running pointer (advanced m*8 per k inside the loop).
    mov     %r10, %rax

    # ----- (a) scale pass: B(i,j) *= alpha (covers the unit diagonal) -----
    mov     %r13, %r8
.Lscale_vec:
    cmp     %r11, %r8
    ja      .Lscale_sca             # while r8 + 32 <= rcx
    vmovupd (%r8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    add     $32, %r8
    jmp     .Lscale_vec
.Lscale_sca:
    cmp     %rcx, %r8
    jae     .Lscale_done
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    add     $8, %r8
    jmp     .Lscale_sca
.Lscale_done:

    # ----- (b) update pass: B(i,:) += (alpha*A(k,i)) * B(k,:) for k = i+1..m-1 -----
    lea     (%r13,%r14), %rbp       # rbp = &B(i+1,0), first k row
.Lkloop:
    cmp     %rdi, %rbp
    jae     .Lkend                  # while rbp < end of B (k < m)

    # c = alpha * A(k,i);  rax points at A(k,i)
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    mov     %r13, %r8               # r8 walks row i
    mov     %rbp, %r9               # r9 walks row k
.Lupd_vec:
    cmp     %r11, %r8
    ja      .Lupd_sca               # while r8 + 32 <= rcx
    vmovupd (%r9), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     # c * B(k,j..j+3)
    vmovupd (%r8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    add     $32, %r8
    add     $32, %r9
    jmp     .Lupd_vec
.Lupd_sca:
    cmp     %rcx, %r8
    jae     .Lupd_done
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    add     $8, %r8
    add     $8, %r9
    jmp     .Lupd_sca
.Lupd_done:
    add     %r14, %rbp              # next k row of B
    add     %rdx, %rax              # next A row, same column i (stride m*8)
    jmp     .Lkloop
.Lkend:

    # advance to next i:
    #   r13: row base of i+1 in B
    #   r10: from &A(i+1, i) to &A(i+2, i+1): add m*8 (next row) + 8 (next col).
    #        Note the k loop accumulates into rax only; r10's value at the
    #        start of iteration i is exactly A + (i+1)*m*8 + i*8.
    add     %r14, %r13
    add     %rdx, %r10
    add     $8, %r10
    dec     %rsi
    jnz     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm
