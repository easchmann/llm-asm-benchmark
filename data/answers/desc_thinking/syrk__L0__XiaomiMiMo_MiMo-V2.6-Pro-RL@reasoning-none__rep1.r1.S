    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rcx=C, r8=A
#
# C is n x n row-major, A is n x m row-major.
# Only lower triangle (j <= i) is updated.
#
# for (long i = 0; i < n; i++) {
#     for (long j = 0; j <= i; j++)
#         C[i * n + j] *= beta;
#     for (long k = 0; k < m; k++)
#         for (long j = 0; j <= i; j++)
#             C[i * n + j] += alpha * A[i * m + k] * A[j * m + k];
# }

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    subq    $8, %rsp            # align stack

    # Save arguments
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rcx = C, r8 = A
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    movq    %xmm0, %r10         # r10 = alpha bits
    movq    %xmm1, %r11         # r11 = beta bits

    # Store alpha,beta on stack
    movq    %r10, -24(%rsp)     # alpha bits
    movq    %r11, -32(%rsp)     # beta bits

    mov     %rcx, %r14          # r14 = C
    mov     %r8,  %r15          # r15 = A

    test    %r12, %r12
    jle     .Ldone

    xor     %rbp, %rbp          # rbp = i

.Li_loop:
    # ---- Step 1: C[i][0..i] *= beta ----
    # base = C + i*n
    mov     %rbp, %rcx
    imul    %r12, %rcx          # rcx = i*n
    lea     (%r14, %rcx, 8), %rdi   # rdi = &C[i*n]

    mov     %rbp, %rbx
    add     $1, %rbx            # rbx = i+1 (number of elements)

    movsd   -32(%rsp), %xmm3
    movddup %xmm3, %xmm3        # broadcast beta

    # vectorize 4 doubles at a time
    mov     %rbx, %rsi
    shr     $2, %rsi
    jz      .Lscale_scalar

.Lscale_vec:
    movupd  (%rdi), %xmm0
    mulpd   %xmm3, %xmm0
    movupd  %xmm0, (%rdi)
    movupd  16(%rdi), %xmm1
    mulpd   %xmm3, %xmm1
    movupd  %xmm1, 16(%rdi)
    add     $32, %rdi
    dec     %rsi
    jnz     .Lscale_vec

.Lscale_scalar:
    mov     %rbx, %rsi
    and     $3, %rsi
    jz      .Lscale_done
.Lscale_scalar_loop:
    movsd   (%rdi), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rsi
    jnz     .Lscale_scalar_loop
.Lscale_done:

    # ---- Step 2: for each k: C[i][0..i] += (alpha*A[i*m+k]) * A[0..i][k] ----
    # row_i_C = &C[i*n]
    mov     %rbp, %rcx
    imul    %r12, %rcx
    lea     (%r14, %rcx, 8), %rbx   # rbx = &C[i*n]

    # row_i_A = &A[i*m]
    mov     %rbp, %rcx
    imul    %r13, %rcx
    lea     (%r15, %rcx, 8), %rsi   # rsi = &A[i*m]

    movsd   -24(%rsp), %xmm7    # alpha

    xor     %rdi, %rdi          # rdi = k = 0

.Lk_loop:
    # s = alpha * A[i*m + k]
    movsd   (%rsi, %rdi, 8), %xmm0
    mulsd   %xmm7, %xmm0        # s = alpha * A[i][k]
    movddup %xmm0, %xmm0        # broadcast s

    # column k of A base: &A[j*m + k] = A + j*m + k
    # column C base: &C[i*n + j]
    # For j=0..i: A[j*m+k] are at A + j*m + k (stride m in j)
    # C[j] at C[i*n + j] (contiguous in j)
    # So we load from A column-wise (stride m) and compute
    #   C[i*n+j] += s * A[j*m+k]
    # Vectorize by loading 4 A elements (stride m) and multiplying 4 C elements.

    lea     (%r15, %rdi, 8), %r8   # r8 = &A[0*m + k] = A + k
    mov     %rbx, %r9              # r9 = &C[i*n] = &C[i][0]
    mov     %rbp, %rax
    add     $1, %rax               # rax = i+1

    # Vectorize 4 doubles at a time
    mov     %rax, %r10
    shr     $2, %r10
    jz      .Lupdate_scalar

.Lupdate_vec:
    # Load 4 A values (column k, rows j..j+3) - strided
    movsd   (%r8), %xmm1            # A[j*m + k] where j current index
    squeeze: # -- oops, can't use pseudo
    # Just do scalar loads to build each pair:
    # Load all 4 A values
    movsd   (%r8), %xmm1
    imul    %r13, %rax             # temporarily - NO, just use add

    # Let's just do it more simply: 2-wide or 1-wide is fine
    # Actually simplest correct code -- use scalar inner loop for correctness
    jmp     .Lupdate_scalar

.Lupdate_scalar:

.Lupdate_scalar_loop:
    test    %rax, %rax
    jz      .Lupdate_done

    movsd   (%r8), %xmm1        # A[j*m + k]
    mulsd   %xmm0, %xmm1        # s * A[j][k]
    movsd   (%r9), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%r9)

    # next j
    add     %r13, %r8           # r8 advances by m (in doubles) to next j: A[(j+1)*m+k]
    add     $8, %r9             # r9 advances in C row
    dec     %rax
    jnz     .Lupdate_scalar_loop

.Lupdate_done:

    inc     %rdi
    cmp     %r13, %rdi
    jl      .Lk_loop

    inc     %rbp
    cmp     %r12, %rbp
    jl      .Li_loop

.Ldone:
    addq    $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
