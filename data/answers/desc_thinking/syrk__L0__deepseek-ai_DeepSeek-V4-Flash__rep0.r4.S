    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r8, rdx             # C
    mov     r9, rcx             # A

    # Broadcast beta to ymm1, alpha to ymm2 (using AVX)
    vbroadcastsd ymm1, xmm1     # ymm1 = [beta, beta, beta, beta]
    vbroadcastsd ymm0, xmm0     # ymm0 = [alpha, alpha, alpha, alpha]

    # Outer loop over i
    xor     r10, r10            # i = 0
.Louter_i:
    cmp     r10, rdi
    jge     .Ldone

    # Compute C_row = C + i*n (8 bytes per double)
    mov     rax, rdi
    imul    rax, r10            # rax = i*n
    lea     r11, [r8 + rax*8]   # r11 = &C[i][0]

    # Compute A_row = A + i*m (8 bytes per double)
    mov     rax, rsi
    imul    rax, r10            # rax = i*m
    lea     r12, [r9 + rax*8]   # r12 = &A[i][0]

    # Step 1: Multiply C[i][j] by beta for j = 0..i
    xor     r13, r13            # j = 0
.Lbeta_loop:
    cmp     r13, r10
    jg      .Lbeta_done

    movsd   (%r11, r13, 8), xmm4
    mulsd   xmm4, xmm1          # multiply by beta
    movsd   xmm4, (%r11, r13, 8)

    inc     r13
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: k loop
    xor     r15, r15            # k = 0
.Lloop_k:
    cmp     r15, rsi
    jge     .Lnext_i

    # Load A[i][k] and broadcast to ymm4
    movsd   (%r12, r15, 8), xmm4     # xmm4 = A[i][k]
    vbroadcastsd ymm4, xmm4          # ymm4 = [A[i][k]] * 4

    # j loop: for j = 0..i
    xor     r13, r13            # j = 0
.Lloop_jk:
    cmp     r13, r10
    jg      .Lnext_k

    # Load A[j][k]
    mov     rax, rsi
    imul    rax, r13            # rax = j*m
    add     rax, r15
    movsd   (%r9, rax, 8), xmm5      # xmm5 = A[j][k]

    # Compute alpha * A[i][k] * A[j][k]
    mulsd   xmm5, xmm4          # multiply by A[i][k]
    mulsd   xmm5, xmm0          # multiply by alpha (scalar)

    # Add to C[i][j]
    movsd   (%r11, r13, 8), xmm6
    addsd   xmm6, xmm5
    movsd   xmm6, (%r11, r13, 8)

    inc     r13
    jmp     .Lloop_jk

.Lnext_k:
    inc     r15
    jmp     .Lloop_k

.Lnext_i:
    inc     r10
    jmp     .Louter_i

.Ldone:
    vzeroupper                  # clear upper AVX registers
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size syrk, .-syrk
