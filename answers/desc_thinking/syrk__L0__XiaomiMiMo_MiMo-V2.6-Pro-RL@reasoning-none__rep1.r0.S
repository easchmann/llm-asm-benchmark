    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64 ABI:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rcx = C (5th arg), r8 = A
# We'll implement:
#   for i in 0..n-1:
#     for j in 0..i: C[i*n+j] *= beta
#     for k in 0..m-1:
#        s = alpha*A[i*m+k]
#        for j in 0..i: C[i*n+j] += s*A[j*m+k]
#
# Notes: transpose-free "GEMV" (syrk) computed as a column-of-A sweep.
# We use vectorized(4x double) inner loops where the scalar epilogue
# handles the rem. Everything is done in a straightforward, cache-friendly
# way; alignment is handled with unaligned loads (movupd) for safety.

syrk:
    # callee-saved
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # arguments reordering to keep them handy
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r9           # r9  = m
    movq    %xmm0, %r10         # r10 = alpha (as bits)
    movq    %xmm1, %r11         # r11 = beta  (as bits)

    # save alpha and beta to stack for repeated broadcast
    subq    $64, %rsp
    movq    %xmm0, 8(%rsp)
    movsd   %xmm1, (%rsp)

    # r13 = C, r14 = A
    mov     %rcx, %r13
    mov     %r8, %r14

    # quick exit if n==0
    test    %r12, %r12
    jle     .Ldone

    xor     %r15, %r15          # i = 0
.Li_loop:
    # --- step 1: scale row i of C (elements 0..i) by beta ---
    # start = C + i*n
    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%r13, %rax, 8), %rdi   # rdi = &C[i*n]

    mov     %r15, %rdx
    add     $1, %rdx            # rdx = i+1

    movsd   (%rsp), %xmm3       # beta
    movddup %xmm3, %xmm3        # broadcast beta

    # vectorized part: 4 doubles at a time
    mov     %rdx, %rcx
    shr     $2, %rcx
    jz      .Lscale_scalar

.Lscale_vec:
    movupd  (%rdi), %xmm0
    mulpd   %xmm3, %xmm0
    movupd  %xmm0, (%rdi)
    movupd  16(%rdi), %xmm1
    mulpd   %xmm3, %xmm1
    movupd  %xmm1, 16(%rdi)
    add     $32, %rdi
    dec     %rcx
    jnz     .Lscale_vec
    
.Lscale_scalar:
    mov     %rdx, %rcx
    and     $3, %rcx
    jz      .Lscale_done
.Lscale_scalar_loop:
    movsd   (%rdi), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lscale_scalar_loop
.Lscale_done:

    # --- step 2: rank-1 update for each k ---
    # base pointers for the row i
    # row_i_C = C + i*n
    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%r13, %rax, 8), %rbx   # rbx = &C[i*n]

    # row_i_A = A + i*m
    mov     %r15, %rax
    imul    %r9, %rax
    lea     (%r14, %rax, 8), %r8    # r8 = &A[i*m]

    movq    8(%rsp), %xmm7
    movddup %xmm7, %xmm7        # broadcast alpha

    xor     %rdi, %rdi          # k = 0
.Lk_loop:
    # s = alpha * A[i*m + k]
    movsd   (%r8, %rdi, 8), %xmm0
    mulsd   %xmm7, %xmm0        # s = alpha * A[i][k]
    movddup %xmm0, %xmm0        # broadcast s

    # rax = &A[0*m + k] = A + k
    lea     (%r14, %rdi, 8), %rax
    # rdx = &C[i*n + 0] = rbx
    mov     %rbx, %rdx

    # inner loop j = 0..i
    mov     %r15, %rcx          # rcx = i
    add     $1, %rcx            # rcx = i+1

    mov     %rcx, %rsi
    shr     $2, %rsi
    jz      .Lupdate_scalar

.Lupdate_vec:
    # A[j][k] = A + j*m + k -> we need stride m*8 between rows
    # We'll load A[j..j+3][k] using scalar loads into xmm then build vector.
    # For better throughput we just do 4 scalar loads/unpacked in v.
    movsd   (%rax), %xmm1       # A[0][k]
    add     %r9, %rax           # advance to next row of A (j+1)
    movsd   (%rax), %xmm2
    add     %r9, %rax
    movsd   (%rax), %xmm3
    add     %r9, %rax
    movsd   (%rax), %xmm4
    add     %r9, %rax

    # pack: xmm1, xmm2, xmm3, xmm4 into xmm1 (low 2) and xmm2 (high 2)?
    # Just use unpcklpd or shufpd; simpler: use 2 xmm's each 2 doubles.
    # explicitly:
    unpcklpd %xmm2, %xmm1       # xmm1 = [A0k, A1k]
    unpcklpd %xmm4, %xmm3       # xmm3 = [A2k, A3k]

    movupd  (%rdx), %xmm5       # C[i][0..1]
    mulpd   %xmm0, %xmm1
    addpd   %xmm1, %xmm5
    movupd  %xmm5, (%rdx)

    movupd  16(%rdx), %xmm5
    mulpd   %xmm0, %xmm3
    addpd   %xmm3, %xmm5
    movupd  %xmm5, 16(%rdx)

    add     $32, %rdx

    dec     %rsi
    jnz     .Lupdate_vec

.Lupdate_scalar:
    mov     %rcx, %rsi
    and     $3, %rsi
    jz      .Lupdate_done

.Lupdate_scalar_loop:
    movsd   (%rax), %xmm1       # A[j][k]
    add     %r9, %rax
    mulsd   %xmm0, %xmm1
    movsd   (%rdx), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rdx)
    add     $8, %rdx

    dec     %rsi
    jnz     .Lupdate_scalar_loop

.Lupdate_done:

    inc     %rdi                # k++
    cmp     %r9, %rdi
    jl      .Lk_loop

    # next i
    inc     %r15
    cmp     %r12, %r15
    jl      .Li_loop

.Ldone:
    addq    $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
