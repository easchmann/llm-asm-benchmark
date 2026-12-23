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

    # Broadcast beta to ymm1, alpha to ymm2 using SSE2
    movq    xmm2, xmm0          # get alpha bits
    movq    xmm3, xmm1          # get beta bits
    shufpd  $0, xmm0, xmm0      # duplicate alpha in low 64 bits
    shufpd  $0, xmm1, xmm1      # duplicate beta in low 64 bits

    # We'll use scalar for beta and alpha broadcast for vector ops
    vmovddup xmm1, xmm1         # duplicate beta scalar in both lanes
    vmovddup xmm0, xmm0         # duplicate alpha scalar in both lanes

    # Outer loop over i
    xorq    r10, r10            # i = 0
.Louter_i:
    cmpq    r10, rdi
    jge     .Ldone

    # Compute C_row = C + i*n (8 bytes per double)
    movq    rax, r10
    imulq   rax, rdi
    shlq    $3, rax             # multiply by 8
    leaq    r11, (%r8, rax)     # r11 = &C[i][0]

    # Compute A_row = A + i*m (8 bytes per double)
    movq    rax, r10
    imulq   rax, rsi
    shlq    $3, rax
    leaq    r12, (%r9, rax)     # r12 = &A[i][0]

    # Step 1: Multiply C[i][j] by beta for j = 0..i
    xorq    r13, r13            # j = 0
.Lbeta_loop:
    cmpq    r13, r10
    jg      .Lbeta_done

    movsd   (%r11, r13, 8), xmm4
    mulsd   xmm4, xmm1          # multiply by beta
    movsd   xmm4, (%r11, r13, 8)

    incq    r13
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: k loop
    xorq    r15, r15            # k = 0
.Lloop_k:
    cmpq    r15, rsi
    jge     .Lnext_i

    # Load A[i][k] and broadcast
    movq    rax, r15
    movsd   (%r12, rax, 8), xmm4     # xmm4 = A[i][k]
    vbroadcastsd ymm4, xmm4          # broadcast for j loop (AVX)

    # j loop: for j = 0..i
    xorq    r13, r13            # j = 0
.Lloop_jk:
    cmpq    r13, r10
    jg      .Lnext_k

    # Load A[j][k]
    movq    rax, r13
    imulq   rax, rsi
    addq    rax, r15
    movsd   (%r9, rax, 8), xmm5      # xmm5 = A[j][k]

    # Compute alpha * A[i][k] * A[j][k]
    mulsd   xmm5, xmm4         # multiply by A[i][k]
    mulsd   xmm5, xmm0         # multiply by alpha (scalar)

    # Add to C[i][j]
    movsd   (%r11, r13, 8), xmm6
    addsd   xmm6, xmm5
    movsd   xmm6, (%r11, r13, 8)

    incq    r13
    jmp     .Lloop_jk

.Lnext_k:
    incq    r15
    jmp     .Lloop_k

.Lnext_i:
    incq    r10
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
