# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k*m+i] * B[k*n+j])
# for a unit lower triangular A (only strictly lower entries read) and a
# row-major m x n matrix B updated in place. The loop order of the
# reference is reproduced exactly: for each i, B row i is read fresh and
# rows k > i are still the original input at that point (they are only
# written when the outer loop reaches them), and the products are summed
# in ascending k, so results are bit-identical to the reference.
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only SSE2 (universally available on x86-64): no VEX/AVX encodings
# anywhere. All packed memory accesses are done with unaligned moves
# (movupd/movsd); no memory operand with an alignment requirement is ever
# applied to data that may be misaligned. No calls, no ABI-visible state
# save for caller-saved registers, stack balanced.

    .text
    .globl trmm
    .type  trmm, @function
    .p2align 4
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    mov     %rdi, %r13
    shl     $3, %r13                 # r13 = 8*m  : A row stride in bytes
    mov     %rsi, %r14
    shl     $3, %r14                 # r14 = 8*n  : B row stride in bytes
    mov     %r13, %r15
    imul    %rdi, %r15               # r15 = 8*m*m : size of A in bytes
    mov     %rsi, %rbp
    and     $-2, %rbp                # even number of columns for 2-wide path
    shl     $4, %rbp                 # rbp = bytes of B row handled 2-wide

    movapd  %xmm0, %xmm3
    unpcklpd %xmm0, %xmm3            # xmm3 = {alpha, alpha}; xmm0 stays scalar

    xor     %r9d, %r9d               # i = 0
.Li_loop:
    mov     %r9, %r10
    imul    %r14, %r10
    add     %r8, %r10                # r10 = &B[i*n]

    # k-loop limit: A + 8*(m*m + i); column-pointer ak starts at
    # A + 8*((i+1)*m + i) and steps 8*m, so it stops exactly there,
    # covering k = i+1 .. m-1.
    lea     (,%r9,8), %rax
    add     %r15, %rax
    add     %rcx, %rax

    xor     %r12d, %r12d             # r12 = byte column offset in B row

    # ---- 2-wide (SSE) columns ----
.Lj_vec:
    cmp     %rbp, %r12
    jae     .Lj_tail

    movupd  (%r10,%r12), %xmm2       # acc = B[i][j..j+1]

    mov     %r9, %rbx
    imul    %r13, %rbx
    lea     (%rbx,%r9,8), %rbx
    add     %r13, %rbx
    add     %rcx, %rbx               # rbx = &A[(i+1)*m + i]

    lea     (%r10,%r12), %r11
    add     %r14, %r11               # r11 = &B[(i+1)*n + j]
.Lk_vec:
    cmp     %rax, %rbx
    je      .Lk_vec_end
    movsd   (%rbx), %xmm1
    shufpd  $0, %xmm1, %xmm1         # {A[k*m+i], A[k*m+i]}
    movupd  (%r11), %xmm4            # B[k][j..j+1]  (unaligned load)
    mulpd   %xmm4, %xmm1
    addpd   %xmm1, %xmm2
    add     %r13, %rbx
    add     %r14, %r11
    jmp     .Lk_vec
.Lk_vec_end:
    mulpd   %xmm3, %xmm2             # scale by alpha
    movupd  %xmm2, (%r10,%r12)
    add     $16, %r12
    jmp     .Lj_vec

    # ---- scalar remainder columns (n % 2) ----
.Lj_tail:
    cmp     %r14, %r12               # r14 = 8*n : end of B row
    jae     .Li_next

    movsd   (%r10,%r12), %xmm2       # acc = B[i][j]

    mov     %r9, %rbx
    imul    %r13, %rbx
    lea     (%rbx,%r9,8), %rbx
    add     %r13, %rbx
    add     %rcx, %rbx

    lea     (%r10,%r12), %r11
    add     %r14, %r11
.Lk_scal:
    cmp     %rax, %rbx
    je      .Lk_scal_end
    movsd   (%rbx), %xmm1            # A[k*m + i]
    mulsd   (%r11), %xmm1            # * B[k][j]   (scalar, unaligned ok)
    addsd   %xmm1, %xmm2
    add     %r13, %rbx
    add     %r14, %r11
    jmp     .Lk_scal
.Lk_scal_end:
    mulsd   %xmm0, %xmm2             # scale by alpha
    movsd   %xmm2, (%r10,%r12)
    add     $8, %r12
    jmp     .Lj_tail

.Li_next:
    inc     %r9
    cmp     %rdi, %r9
    jl      .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
