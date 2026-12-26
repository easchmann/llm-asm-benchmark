.text
.balign 16
.globl syrk
.type syrk,@function

syrk:
    # void syrk(long n, long m, double alpha, double beta,
    #           double *C, const double *A)
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    # rdx = C, rcx = A (after mov)
    # Stack: 8(rsp) = C, 16(rsp) = A
    # We follow System V AMD64 ABI.

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # n
    movq    %rsi, %r15        # m
    movq    %rdx, %r12        # C
    movq    %rcx, %r13        # A

    # Load scalars alpha, beta into vector registers
    vmovsd  %xmm0, %xmm5      # alpha (scalar)
    vmovsd  %xmm1, %xmm6      # beta  (scalar)
    vbroadcastsd %xmm5, %ymm5 # ymm5 = alpha (4 copies)
    vbroadcastsd %xmm6, %ymm6 # ymm6 = beta  (4 copies)

    # Precompute row strides in bytes
    movq    %r14, %rax        # n
    imulq   $8, %rax, %r8     # ldc_bytes = n * 8
    movq    %r15, %rax        # m
    imulq   $8, %rax, %r9     # lda_bytes = m * 8

    xorq    %rbp, %rbp        # k = 0

.L_k_loop:
    cmpq    %r15, %rbp
    jge     .L_k_done

    # For each k, we do:
    #   a_col = A + k  (stride lda_bytes)
    #   for i = 0..n-1:
    #       aik = a_col[i * lda_bytes]
    #       for j = 0..i step 4:
    #           C[i,j:j+3] = beta*C[i,j:j+3] + alpha * aik * A[k,j:j+3]
    # Note: A[k, j] is at A + k*lda_bytes + j*8

    # Base pointers for this k
    leaq    (%r13,%rbp,8), %rsi       # A + k*8  (start of row k)
    leaq    (%r12,%rbp,8), %rdi       # C + k*8  (diagonal start for row k? Actually C[k,k] is at C + k*ldc + k)

    # We will iterate i from 0 to n-1
    xorq    %rax, %rax        # i = 0
.L_i_loop:
    cmpq    %r14, %rax
    jge     .L_i_done

    # Load aik = A[i, k] = *(A + i*lda_bytes + k*8)
    # rsi = A + k*8, but we need A + i*lda_bytes + k*8
    # Better: compute address of A[i, k]
    leaq    (%r13,%rax,8), %rdx   # A + i*8 (wrong stride)
    # Actually lda_bytes = m*8, so row i starts at A + i*lda_bytes
    # We have r13 = A, r9 = lda_bytes
    leaq    (%r13,%rax,8), %rdx   # This is A + i*8, not correct.
    # Let's do: row_i_A = A + i * lda_bytes
    movq    %rax, %r10
    imulq   %r9, %r10             # r10 = i * lda_bytes
    leaq    (%r13,%r10), %r10     # r10 = &A[i,0]
    vmovsd  (%r10,%rbp,8), %xmm7  # aik = A[i, k]
    vbroadcastsd %xmm7, %ymm7     # ymm7 = aik (4 copies)

    # Now iterate j from 0 to i step 4
    xorq    %rbx, %rbx            # j = 0
.L_j_loop:
    cmpq    %rax, %rbx
    jg      .L_j_done

    # Compute address of C[i, j]
    # C[i, j] = C + i*ldc_bytes + j*8
    movq    %rax, %r11
    imulq   %r8, %r11             # r11 = i * ldc_bytes
    leaq    (%r12,%r11), %r11     # r11 = &C[i,0]
    leaq    (%r11,%rbx,8), %r11   # r11 = &C[i, j]

    # Load C[i, j:j+3] (up to 4 elements, but may be partial at end)
    # We need to handle the case where j+3 > i (upper triangle not updated)
    # Since we only update lower triangle (j <= i), and we step by 4,
    # the last iteration may have j <= i < j+3.
    # We'll use masked load/store or scalar for remainder.
    # For simplicity, we can do vector for full 4, and scalar for remainder.
    # But we can also use vmovupd and blend.
    # Let's do: if (j+3 <= i) vector else scalar.
    leaq    3(%rbx), %rcx
    cmpq    %rax, %rcx
    jg      .L_j_scalar

    # Vector path: j+3 <= i
    vmovupd (%r11), %ymm0         # load C[i, j:j+3]
    vmulpd  %ymm6, %ymm0, %ymm0   # beta * C
    # Load A[k, j:j+3] = A + k*lda_bytes + j*8
    leaq    (%r13,%rbp,8), %rdx   # A + k*8 (wrong, need k*lda_bytes)
    # A[k, j] = A + k*lda_bytes + j*8
    movq    %rbp, %rdx
    imulq   %r9, %rdx             # rdx = k * lda_bytes
    leaq    (%r13,%rdx), %rdx     # rdx = &A[k,0]
    leaq    (%rdx,%rbx,8), %rdx   # rdx = &A[k, j]
    vmovupd (%rdx), %ymm1         # load A[k, j:j+3]
    vfmadd231pd %ymm7, %ymm5, %ymm1  # ymm1 = alpha * aik * A[k,j:j+3]
    vaddpd  %ymm1, %ymm0, %ymm0   # beta*C + alpha*aik*A
    vmovupd %ymm0, (%r11)         # store

    addq    $4, %rbx
    jmp     .L_j_loop

.L_j_scalar:
    # Scalar remainder: j <= i < j+3
    # We'll do up to 3 elements
    movq    %rbx, %rcx
    subq    %rax, %rcx
    jg      .L_j_done             # j > i, should not happen due to loop condition
    # Actually loop condition is j <= i, so we process j, j+1, j+2 while <= i
    # rcx = i - j (0,1,2)
    # We'll just loop scalar
    movq    %rbx, %rdx
.L_scalar_loop:
    cmpq    %rax, %rdx
    jg      .L_j_done
    # C[i, rdx] = beta*C[i, rdx] + alpha*aik*A[k, rdx]
    leaq    (%r11,%rdx,8), %r11   # wait, r11 is &C[i, j], we need &C[i, rdx]
    # Better: compute base &C[i,0] again
    movq    %rax, %r11
    imulq   %r8, %r11
    leaq    (%r12,%r11), %r11
    leaq    (%r11,%rdx,8), %r11
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    # A[k, rdx]
    movq    %rbp, %r10
    imulq   %r9, %r10
    leaq    (%r13,%r10), %r10
    leaq    (%r10,%rdx,8), %r10
    vmovsd  (%r10), %xmm1
    vfmadd231sd %xmm7, %xmm5, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    incq    %rdx
    jmp     .L_scalar_loop

.L_j_done:
    incq    %rax
    jmp     .L_i_loop

.L_i_done:
    incq    %rbp
    jmp     .L_k_loop

.L_k_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
