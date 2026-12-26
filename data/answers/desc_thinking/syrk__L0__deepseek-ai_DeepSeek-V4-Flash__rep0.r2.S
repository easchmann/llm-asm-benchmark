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
    xorq    r10, r10            # i = 0
.Louter_i:
    cmpq    r10, rdi
    jge     .Ldone

    # Compute C_row = C + i*n
    movq    rax, r10
    imulq   rax, rdi
    leaq    r11, (%r8, rax, 8)   # r11 = &C[i][0]

    # Compute A_row = A + i*m
    movq    rax, r10
    imulq   rax, rsi
    leaq    r12, (%r9, rax, 8)   # r12 = &A[i][0]

    # Step 1: Multiply C[i][j] by beta for j = 0..i
    xorq    r13, r13            # j = 0
.Lbeta_loop:
    cmpq    r13, r10
    jg      .Lbeta_done

    vmovsd  xmm3, (%r11, r13, 8)
    vmulsd  xmm3, xmm3, xmm1
    vmovsd  (%r11, r13, 8), xmm3

    incq    r13
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: k loop
    xorq    r15, r15            # k = 0
.Lloop_k:
    cmpq    r15, rsi
    jge     .Lnext_i

    # Load A[i][k]
    movq    rax, r15
    vmovsd  xmm4, (%r12, rax, 8)     # xmm4 = A[i][k]
    vbroadcastsd ymm4, xmm4          # broadcast for j loop

    # j loop: for j = 0..i
    xorq    r13, r13            # j = 0
.Lloop_jk:
    cmpq    r13, r10
    jg      .Lnext_k

    # Load A[j][k]
    movq    rax, r13
    imulq   rax, rsi
    addq    rax, r15
    vmovsd  xmm5, (%r9, rax, 8)      # xmm5 = A[j][k]

    # Compute alpha * A[i][k] * A[j][k]
    vmulsd  xmm5, xmm5, xmm4
    vmulsd  xmm5, xmm5, xmm2

    # Add to C[i][j]
    vmovsd  xmm3, (%r11, r13, 8)
    vaddsd  xmm3, xmm3, xmm5
    vmovsd  (%r11, r13, 8), xmm3

    incq    r13
    jmp     .Lloop_jk

.Lnext_k:
    incq    r15
    jmp     .Lloop_k

.Lnext_i:
    incq    r10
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
