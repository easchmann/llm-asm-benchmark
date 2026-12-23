# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes, for i = 0..m-1 (in increasing order) and every column j:
#     B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# Rows k > i of B are still unmodified when row i is processed, so the
# update is done in place. Each element accumulates over k in ascending
# order, using separate multiply and add (no FMA), to match the reference's
# rounding. Columns are processed 4 at a time with AVX; the remainder uses
# scalar VEX-encoded ops to avoid SSE/AVX transition penalties.
#
# Arguments (System V): rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
#
# Register use:
#   r8  = m               r10 = n*8 (row stride of B in bytes, also j limit)
#   r11 = m*8 (row stride of A in bytes)
#   r12 = i               rbx = &B[i][0]
#   r13 = &A[i+1][i]      r14 = m-1-i (number of k terms)
#   r15 = j (byte offset) rax, rdi, rbp = temporaries (rdi = &B[k][j], rbp = k counter)
#   ymm7 / xmm7 = alpha (broadcast)

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r8                # r8  = m
    mov     %rsi, %r10
    shl     $3, %r10                 # r10 = n*8
    mov     %r8, %r11
    shl     $3, %r11                 # r11 = m*8

    vbroadcastsd %xmm0, %ymm7        # ymm7 = alpha in all lanes (AVX2 reg form)

    xor     %r12, %r12               # i = 0

.Li:
    cmp     %r8, %r12
    jge     .Ldone

    # rbx = &B[i][0]
    mov     %r12, %rbx
    imul    %r10, %rbx
    add     %rcx, %rbx

    # r13 = &A[i+1][i] = A + i*8 + (i+1)*m*8
    lea     1(%r12), %rax
    imul    %r11, %rax
    lea     (%rdx,%r12,8), %r13
    add     %rax, %r13

    # r14 = m - 1 - i
    mov     %r8, %r14
    sub     %r12, %r14
    dec     %r14

    xor     %r15, %r15               # j = 0 (bytes)

# ---- vector loop: 4 columns at a time ----
.Lj4:
    lea     32(%r15), %rax
    cmp     %r10, %rax
    jg      .Ltail                   # if j+4 > n, go to scalar tail

    vmovupd (%rbx,%r15), %ymm0       # acc = B[i][j..j+3]

    test    %r14, %r14
    jz      .Lstore4

    mov     %r13, %rax               # rax -> A[k][i], k = i+1
    lea     (%rbx,%r10), %rdi        # rdi -> B[i+1][0]
    add     %r15, %rdi               # rdi -> B[i+1][j]
    mov     %r14, %rbp               # rbp = k count

.Lk4:
    vbroadcastsd (%rax), %ymm1       # a = A[k][i]
    vmovupd (%rdi), %ymm2            # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2      # a * B[k][j..]
    vaddpd  %ymm2, %ymm0, %ymm0      # acc += a * B[k][j..]
    add     %r11, %rax               # next row of A (column i)
    add     %r10, %rdi               # next row of B
    dec     %rbp
    jnz     .Lk4

.Lstore4:
    vmulpd  %ymm7, %ymm0, %ymm0      # acc *= alpha
    vmovupd %ymm0, (%rbx,%r15)
    add     $32, %r15
    jmp     .Lj4

# ---- scalar tail: remaining columns one at a time ----
.Ltail:
    cmp     %r10, %r15
    jge     .Lnext_i

.Lj1:
    vmovsd  (%rbx,%r15), %xmm1       # acc = B[i][j]

    test    %r14, %r14
    jz      .Lstore1

    mov     %r13, %rax
    lea     (%rbx,%r10), %rdi
    add     %r15, %rdi
    mov     %r14, %rbp

.Lk1:
    vmovsd  (%rax), %xmm2            # a = A[k][i]
    vmulsd  (%rdi), %xmm2, %xmm2     # a * B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1      # acc += a * B[k][j]
    add     %r11, %rax
    add     %r10, %rdi
    dec     %rbp
    jnz     .Lk1

.Lstore1:
    vmulsd  %xmm7, %xmm1, %xmm1      # acc *= alpha
    vmovsd  %xmm1, (%rbx,%r15)
    add     $8, %r15
    cmp     %r10, %r15
    jl      .Lj1

.Lnext_i:
    inc     %r12
    jmp     .Li

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size  trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
