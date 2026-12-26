# ---------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes  B := alpha * A^T * B  in place.
#   A : m x m unit lower triangular, row-major (diagonal implicitly 1;
#       only entries A(k,i) with k > i are ever read, others ignored).
#   B : m x n, row-major, overwritten with the result.
#
# Identity used (since A^T is unit *upper* triangular):
#   B(i,j) := alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )
#
# Algorithm: for every i (ascending), accumulate the rows k > i into
# row i of B (those rows are still untouched/original), then scale row i
# by alpha.  Rows 0..i-1 are already final and are never read again; rows
# k > i are only modified in later outer iterations, so they still hold
# their original values while they are being used.  This makes the
# in-place update safe.
#
# Vectorization is over the columns j of B: 4 doubles per ymm for the
# main loop plus a scalar tail for n % 4 remaining columns.
# Instructions used: AVX / AVX2 only.
# ---------------------------------------------------------------------------

    .text
    .globl  trmm
    .type   trmm, @function
    .p2align 4
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load arguments (SysV: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B)
    mov     %rdi, %rbx                  # rbx = m
    mov     %rsi, %rbp                  # rbp = n
    mov     %rdx, %r12                  # r12 = A
    mov     %rcx, %r13                  # r13 = B

    vbroadcastsd %xmm0, %ymm10         # ymm10 = alpha in all lanes

    xor     %r14, %r14                  # i = 0
.Louter:
    # rdi = 8*m   (column stride of A in bytes)
    mov     %rbx, %rdi
    shl     $3, %rdi

    # r15 = &A(i,i) = A + (i*m + i)*8
    mov     %r14, %rax
    imul    %rbx, %rax
    add     %r14, %rax
    lea     (%r12,%rax,8), %r15

    # rdx = &B(i,0) = B + (i*n)*8
    mov     %r14, %rax
    imul    %rbp, %rax
    lea     (%r13,%rax,8), %rdx

    # rsi = 8*n   (row stride of B in bytes)
    mov     %rbp, %rsi
    shl     $3, %rsi

    # number of contributions for row i: cnt = m - 1 - i
    mov     %rbx, %r10
    sub     %r14, %r10
    dec     %r10
    jle     .Lscale                     # last row: only scale by alpha

    # r8 = &A(i+1,i) = r15 + 8*m, r9 = &B(i+1,0) = rdx + 8*n
    mov     %r15, %r8
    add     %rdi, %r8
    lea     (%rdx,%rsi), %r9

    # ---- accumulate pass:  B(i,.) += A(k,i) * B(k,.)  for k = i+1..m-1
.Lkloop:
    vbroadcastsd (%r8), %ymm0           # ymm0 = A(k,i) broadcast
    xor     %r11, %r11                  # r11 = byte offset within the row
    mov     %rbp, %rcx
    shr     $2, %rcx                    # rcx = number of full 4-column blocks
    jz      .Lktail
.Lkvec:
    vmulpd  (%r9,%r11), %ymm0, %ymm1    # ymm1 = a * B(k, j..j+3)
    vaddpd  (%rdx,%r11), %ymm1, %ymm1   # ymm1 += B(i, j..j+3)
    vmovupd %ymm1, (%rdx,%r11)          # store back into row i
    add     $32, %r11
    dec     %rcx
    jnz     .Lkvec
.Lktail:
    mov     %rbp, %rcx
    and     $3, %rcx                    # remaining columns  (n % 4)
    jz      .Lknext
.Lktl:
    vmovsd  (%r9,%r11), %xmm2           # B(k,j)
    vmulsd  %xmm0, %xmm2, %xmm2         # a * B(k,j)
    vaddsd  (%rdx,%r11), %xmm2, %xmm2   # += B(i,j)
    vmovsd  %xmm2, (%rdx,%r11)
    add     $8, %r11
    dec     %rcx
    jnz     .Lktl
.Lknext:
    add     %rdi, %r8                   # advance along column i of A
    add     %rsi, %r9                   # advance to row k+1 of B
    dec     %r10
    jnz     .Lkloop

    # ---- scale pass:  B(i,.) *= alpha
.Lscale:
    xor     %r11, %r11
    mov     %rbp, %rcx
    shr     $2, %rcx
    jz      .Lstail
.Lsvec:
    vmovupd (%rdx,%r11), %ymm0
    vmulpd  %ymm10, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r11)
    add     $32, %r11
    dec     %rcx
    jnz     .Lsvec
.Lstail:
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Lnext
.Lstl:
    vmovsd  (%rdx,%r11), %xmm0
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11)
    add     $8, %r11
    dec     %rcx
    jnz     .Lstl
.Lnext:
    inc     %r14
    cmp     %rbx, %r14
    jb      .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
