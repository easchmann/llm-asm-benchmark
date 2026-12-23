    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rcx=C, r8=A
#
# C is n x n row-major, A is n x m row-major.
# Only lower triangle (j <= i) is updated.

syrk:
    # Preserve callee-saved registers we'll use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r15

    # Marshalling: rcx/r8 are caller-saved; move them immediately
    mov     %rcx, %r15          # r15 = C
    mov     %r8,  %r13          # r13 = A

    mov     %rdi, %rbp          # rbp = n
    mov     %rsi, %r12          # r12 = m

    # Save arguments on stack
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Broadcast alpha and beta into vector registers
    movddup (%rsp), %xmm2       # xmm2 = [alpha, alpha]
    movddup 8(%rsp), %xmm3      # xmm3 = [beta, beta]

    # Quick exit if n <= 0
    test    %rbp, %rbp
    jle     .Ldone

    xor     %r8, %r8            # r8 = i = 0

.Li_loop:
    # ---- Step 1: C[i*n .. i*n+i] *= beta ----
    mov     %r8, %rax
    imul    %rbp, %rax          # rax = i*n
    lea     (%r15, %rax, 8), %rdi   # rdi = &C[i*n]
    lea     8(%rdi), %rdx       # rdx = &C[i*n] + 8 (end marker for main vector loop)
    mov     %r8, %rcx
    inc     %rcx                # rcx = count = i+1

    mov     %rcx, %rsi
    shr     $1, %rsi
    jz      .Lscale_tail

.Lscale_vec:
    movupd  (%rdi), %xmm0
    mulpd   %xmm3, %xmm0
    movupd  %xmm0, (%rdi)
    add     $16, %rdi
    cmp     %rdx, %rdi
    jne     .Lscale_vec

.Lscale_tail:
    test    $1, %rcx
    jz      .Lscale_done
    movsd   (%rdi), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdi)

.Lscale_done:
    # ---- Step 2: for each k: C[i*n..i*n+i] += (alpha*A[i*m+k]) * A[0..i][k] ----
    # C row pointer
    mov     %r8, %rax
    imul    %rbp, %rax
    lea     (%r15, %rax, 8), %rbx   # rbx = &C[i*n]
    # A row pointer
    mov     %r8, %rax
    imul    %r12, %rax
    lea     (%r13, %rax, 8), %r10   # r10 = &A[i*m]

    xor     %r9, %r9            # r9 = k = 0

.Lk_loop:
    # s = alpha * A[i*m + k]  (broadcast to both lanes)
    movsd   (%r10, %r9, 8), %xmm0
    mulsd   %xmm2, %xmm0        # scalar alpha * A[i][k]
    movddup %xmm0, %xmm0        # broadcast

    # Inner loop over j = 0..i
    lea     (%r13, %r9, 8), %rdx    # rdx = &A[0*m + k]
    mov     %rbx, %rdi              # rdi = &C[i*n]
    mov     %r8, %rax
    inc     %rax                    # rax = count = i+1

    mov     %rax, %rsi
    shr     $1, %rsi
    jz      .Lupd_tail
    lea     8(%rdi), %r11           # end marker

.Lupd_vec:
    movupd  (%rdi), %xmm1
    movsd   (%rdx), %xmm4
    movsd   (%rdx, %r12, 8), %xmm5  # A[(j+1)*m + k]
    unpcklpd %xmm5, %xmm4           # xmm4 = [A[j][k], A[j+1][k]]
    mulpd   %xmm0, %xmm4
    addpd   %xmm4, %xmm1
    movupd  %xmm1, (%rdi)
    add     $16, %rdi
    # advance rdx by 2*m doubles
    lea     (%rdx, %r12, 8), %rdx
    lea     (%rdx, %r12, 8), %rdx
    cmp     %r11, %rdi
    jne     .Lupd_vec

.Lupd_tail:
    test    $1, %rax
    jz      .Lupd_done
    movsd   (%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi), %xmm4
    addsd   %xmm1, %xmm4
    movsd   %xmm4, (%rdi)

.Lupd_done:
    inc     %r9
    cmp     %r12, %r9
    jl      .Lk_loop

    inc     %r8
    cmp     %rbp, %r8
    jl      .Li_loop

.Ldone:
    addq    $16, %rsp
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
