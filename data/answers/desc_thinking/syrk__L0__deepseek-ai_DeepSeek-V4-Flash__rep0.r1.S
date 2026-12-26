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

    # Broadcast beta to ymm1
    vbroadcastsd ymm1, xmm1

    # Broadcast alpha to ymm2
    vbroadcastsd ymm2, xmm0

    # Outer loop over i
    xor     r10, r10            # i = 0
.Louter_i:
    cmp     r10, rdi
    jge     .Ldone

    # Compute C_row = C + i*n
    mov     rax, r10
    imul    rax, rdi
    lea     r11, [r8 + rax*8]   # r11 = &C[i][0]

    # Compute A_row = A + i*m
    mov     rax, r10
    imul    rax, rsi
    lea     r12, [r9 + rax*8]   # r12 = &A[i][0]

    # Step 1: Multiply C[i][j] by beta for j = 0..i
    xor     r13, r13            # j = 0
.Lbeta_loop:
    cmp     r13, r10
    jg      .Lbeta_done

    vmovsd  xmm3, [r11 + r13*8]
    vmulsd  xmm3, xmm3, xmm1
    vmovsd  [r11 + r13*8], xmm3

    inc     r13
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: k loop
    xor     r15, r15            # k = 0
.Lloop_k:
    cmp     r15, rsi
    jge     .Lnext_i

    # Load A[i][k]
    mov     rax, r15
    vmovsd  xmm4, [r12 + rax*8]     # xmm4 = A[i][k]
    vbroadcastsd ymm4, xmm4          # broadcast for j loop

    # j loop: for j = 0..i
    xor     r13, r13            # j = 0
.Lloop_jk:
    cmp     r13, r10
    jg      .Lnext_k

    # Load A[j][k]
    mov     rax, r13
    imul    rax, rsi
    add     rax, r15
    vmovsd  xmm5, [r9 + rax*8]      # xmm5 = A[j][k]

    # Compute alpha * A[i][k] * A[j][k]
    vmulsd  xmm5, xmm5, xmm4
    vmulsd  xmm5, xmm5, xmm2

    # Add to C[i][j]
    vmovsd  xmm3, [r11 + r13*8]
    vaddsd  xmm3, xmm3, xmm5
    vmovsd  [r11 + r13*8], xmm3

    inc     r13
    jmp     .Lloop_jk

.Lnext_k:
    inc     r15
    jmp     .Lloop_k

.Lnext_i:
    inc     r10
    jmp     .Louter_i

.Ldone:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size syrk, .-syrk
