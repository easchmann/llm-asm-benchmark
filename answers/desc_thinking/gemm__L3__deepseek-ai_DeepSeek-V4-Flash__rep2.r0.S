    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
    # Save callee-saved registers we will use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # We also need to preserve xmm6-xmm15 if we use them, but we will use only
    # vector temps that are caller-saved (xmm0-xmm5, xmm8-xmm15) — but careful,
    # the ABI says xmm6-xmm15 are callee-saved? Actually xmm6-xmm15 are callee-saved,
    # but xmm0-xmm5 are caller-saved. We will use only xmm0-xmm5, xmm8-xmm11 for
    # vector scalars, so all good.

    # Prepare constants / scalars
    # alpha is in xmm0, beta in xmm1 — we'll copy them to registers we can keep.
    vmovapd %xmm0, %xmm8      # xmm8 = alpha
    vmovapd %xmm1, %xmm9      # xmm9 = beta

    # Set up loop counters
    xor     %r10, %r10         # i = 0
    # r11 will hold row stride for C (nj doubles)
    mov     %rsi, %r11         # r11 = nj
    shl     $3, %r11           # nj * 8 bytes

.Li_loop:
    cmp     %rdi, %r10
    jge     .Ldone

    xor     %r12, %r12         # j = 0
.Lj_loop:
    cmp     %rsi, %r12
    jge     .Lnext_i

    # Compute address of C[i][j]
    # C + (i*nj + j) * 8
    mov     %r10, %rax
    imul    %rsi, %rax         # i*nj
    add     %r12, %rax         # + j
    lea     (%rcx,%rax,8), %r13   # r13 = &C[i][j]

    # Initialize accumulator (sum) to 0.0
    vxorpd  %xmm10, %xmm10, %xmm10   # sum = 0.0

    # Inner k loop
    xor     %r14, %r14         # k = 0
    # Row stride for A: nk * 8
    mov     %rdx, %rax
    shl     $3, %rax           # nk*8
    # Column stride for B: nj * 8
    mov     %rsi, %rbx
    shl     $3, %rbx           # nj*8

.Lk_loop:
    cmp     %rdx, %r14
    jge     .Lscale_add

    # Load A[i][k] and B[k][j]
    # A + (i*nk + k) * 8
    mov     %r10, %rax
    imul    %rdx, %rax
    add     %r14, %rax
    lea     (%r8,%rax,8), %r15
    vmovsd  (%r15), %xmm0        # a = A[i][k]

    # B + (k*nj + j) * 8
    mov     %r14, %rax
    imul    %rsi, %rax
    add     %r12, %rax
    lea     (%r9,%rax,8), %r15
    vmovsd  (%r15), %xmm1        # b = B[k][j]

    # Multiply and accumulate
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10

    inc     %r14
    jmp     .Lk_loop

.Lscale_add:
    # C[i][j] = alpha * sum + beta * C[i][j]
    vmovsd  (%r13), %xmm0        # load original C[i][j]
    vmulsd  %xmm9, %xmm0, %xmm0  # beta * C
    vmulsd  %xmm8, %xmm10, %xmm1 # alpha * sum
    vaddsd  %xmm1, %xmm0, %xmm0  # result
    vmovsd  %xmm0, (%r13)        # store back

    inc     %r12
    jmp     .Lj_loop

.Lnext_i:
    inc     %r10
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gemm, .-gemm
