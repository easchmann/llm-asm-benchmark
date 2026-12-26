    .file   "syrk.S"
    .globl  syrk
    .type   syrk, @function

    .text

    .align 16

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V ABI:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r8
    push    %r9
    push    %r10
    push    %r11

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    mov     %rdx, %r14          # r14 = C
    mov     %rcx, %r15          # r15 = A
    # xmm0 = alpha, xmm1 = beta

    xor     %rax, %rax          # i = 0
    cmp     %r12, %rax
    jge     .Ldone

.Louter_loop:
    # i is in %rax
    # Compute pointer to C[i*n + 0]
    mov     %r12, %rbx
    imul    %rax, %rbx          # rbx = i * n
    lea     (%r14, %rbx, 8), %r8  # r8 = &C[i*n + 0]

    # Compute pointer to A[i*m + 0]
    mov     %r13, %rbx
    imul    %rax, %rbx          # rbx = i * m
    lea     (%r15, %rbx, 8), %r9  # r9 = &A[i*m + 0]

    # Multiply C[i*n + 0..i] by beta
    xor     %rdx, %rdx          # j = 0
    cmp     %rax, %rdx
    jg      .Lskip_beta

.Lbeta_loop:
    movsd   (%r8, %rdx, 8), %xmm2   # xmm2 = C[i*n + j]
    mulsd   %xmm1, %xmm2               # xmm2 *= beta
    movsd   %xmm2, (%r8, %rdx, 8)     # C[i*n + j] = xmm2
    inc     %rdx
    cmp     %rax, %rdx
    jle     .Lbeta_loop

.Lskip_beta:
    # Loop over k from 0 to m-1
    xor     %rdx, %rdx          # k = 0
    cmp     %r13, %rdx
    jge     .Lnext_i

.Lk_loop:
    # k is in %rdx
    # A[i*m + k] is at r9 + k*8
    mov     %r13, %rbx
    imul    %rdx, %rbx          # rbx = k * m ... wait no
    # A is n x m, row-major. A[i*m + k] is at A + i*m + k
    # r9 = A + i*m, so A[i*m + k] = r9 + k*8
    lea     (%r9, %rdx, 8), %r10  # r10 = &A[i*m + k]

    # Load A[i*m + k]
    movsd   (%r10), %xmm3       # xmm3 = A[i*m + k]
    mulsd   %xmm0, %xmm3        # xmm3 = alpha * A[i*m + k]

    # Now for j from 0 to i:
    #   C[i*n + j] += xmm3 * A[j*m + k]
    xor     %rcx, %rcx          # j = 0
    cmp     %rax, %rcx
    jg      .Lnext_k

.Lj_loop:
    # j is in %rcx
    # A[j*m + k] is at A + j*m + k
    mov     %r13, %rbx
    imul    %rcx, %rbx          # rbx = j * m
    lea     (%r15, %rbx, 8), %r11  # r11 = &A[j*m + 0]
    lea     (%r11, %rdx, 8), %r11  # r11 = &A[j*m + k]

    movsd   (%r11), %xmm4       # xmm4 = A[j*m + k]
    mulsd   %xmm3, %xmm4        # xmm4 = (alpha * A[i*m + k]) * A[j*m + k]
    movsd   (%r8, %rcx, 8), %xmm5  # xmm5 = C[i*n + j]
    addsd   %xmm4, %xmm5        # xmm5 += xmm4
    movsd   %xmm5, (%r8, %rcx, 8)  # C[i*n + j] = xmm5

    inc     %rcx
    cmp     %rax, %rcx
    jle     .Lj_loop

.Lnext_k:
    inc     %rdx
    cmp     %r13, %rdx
    jl      .Lk_loop

.Lnext_i:
    inc     %rax
    cmp     %r12, %rax
    jl      .Louter_loop

.Ldone:
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, .-syrk
