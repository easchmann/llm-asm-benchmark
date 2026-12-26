# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B <- alpha * (B + tril(A,-1) * B) where A is m x m unit lower
# triangular (only strictly lower part used, read as A[k*m + i]), B is
# m x n row-major and is updated in place, reading rows k > i before
# they are modified (loop order matches the reference implementation).
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit, no FMA needed, no AVX-512).

    .text
    .globl trmm
    .p2align 4
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # scratch slot for alpha

    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    mov     %rdi, %r13
    shl     $3, %r13                 # r13 = 8*m  (A row stride in bytes)
    mov     %rsi, %r14
    shl     $3, %r14                 # r14 = 8*n  (B row stride in bytes)
    mov     %r13, %r15
    imul    %rdi, %r15               # r15 = 8*m*m (size of A in bytes)
    mov     %rsi, %rbp
    and     $-4, %rbp                # number of columns handled by AVX path
    shl     $3, %rbp                 # rbp = bytes covered by AVX path

    # ymm0 = alpha broadcast to all lanes (via memory; AVX form)
    vmovsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0

    xor     %r9d, %r9d               # r9 = i = 0
.Li_loop:
    # r10 = &B[i*n]
    mov     %r9, %r10
    imul    %r14, %r10
    add     %r8, %r10

    # rax = k-loop limit pointer = A + 8*m*m + 8*i
    #     (ak runs over A + (i+1)*m + i .. A + (m-1)*m + i, step 8*m,
    #      so it stops exactly at A + m*m + i)
    lea     (,%r9,8), %rax
    add     %r15, %rax
    add     %rcx, %rax

    # ---- vector columns: chunks of 4 doubles ----
    xor     %r12d, %r12d             # r12 = byte offset j within row
.Lj_vec:
    cmp     %rbp, %r12
    jge     .Lj_tail

    vmovupd (%r10,%r12), %ymm2       # acc = B[i][j..j+3]

    # rbx = &A[(i+1)*m + i] = A + 8*m + i*(8*m + 8)
    mov     %r9, %rbx
    imul    %r13, %rbx
    lea     (%rbx,%r9,8), %rbx
    add     %r13, %rbx
    add     %rcx, %rbx

    # r11 = &B[(i+1)*n + j]
    lea     (%r10,%r12), %r11
    add     %r14, %r11
.Lk_vec:
    cmp     %rax, %rbx               # done with k = i+1 .. m-1 ?
    je      .Lk_vec_end
    vbroadcastsd (%rbx), %ymm1       # alpha_k = A[k*m + i]
    vmulpd  (%r11), %ymm1, %ymm1     # alpha_k * B[k][j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    add     %r13, %rbx
    add     %r14, %r11
    jmp     .Lk_vec
.Lk_vec_end:
    vmulpd  %ymm0, %ymm2, %ymm2      # multiply by alpha
    vmovupd %ymm2, (%r10,%r12)
    add     $32, %r12
    jmp     .Lj_vec

    # ---- scalar remainder columns (n % 4 columns) ----
.Lj_tail:
    cmp     %r14, %r12               # r14 = 8*n -> end of row
    jge     .Li_next

    vmovsd  (%r10,%r12), %xmm2       # acc = B[i][j]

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
    vmovsd  (%rbx), %xmm1            # A[k*m + i]
    vmulsd  (%r11), %xmm1, %xmm1     # * B[k][j]
    vaddsd  %xmm1, %xmm2, %xmm2
    add     %r13, %rbx
    add     %r14, %r11
    jmp     .Lk_scal
.Lk_scal_end:
    vmulsd  %xmm0, %xmm2, %xmm2      # multiply by alpha
    vmovsd  %xmm2, (%r10,%r12)
    add     $8, %r12
    jmp     .Lj_tail

.Li_next:
    inc     %r9
    cmp     %rdi, %r9
    jl      .Li_loop

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
