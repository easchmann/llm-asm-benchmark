# gemm.S
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# Computes C = beta*C + alpha*A*B
# Matrices are row-major: A(ni,nk), B(nk,nj), C(ni,nj)
# Requirements: GNU as, AT&T syntax, x86-64 Linux System V ABI, SSE2/AVX/AVX2, no AVX-512, no calls.

.section .text
.globl gemm
.type gemm, @function
.align 16

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # RCX = alpha (double), R8 = beta (double)
    # R9  = C,       stack+8 = A, stack+16 = B
    movq    %rdi, %r14        # r14 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %r9,  %r15        # r15 = C
    movq    8(%rsp), %r8      # r8  = A  (saved R8 was beta, now A)
    movq    16(%rsp), %r9     # r9  = B  (saved R9 was C, now B)

    # Load alpha, beta into XMM registers
    movsd   %xmm0, %xmm13     # xmm13 = alpha
    movsd   %xmm1, %xmm14     # xmm14 = beta

    # Broadcast alpha and beta to YMM registers (AVX)
    vbroadcastsd %xmm13, %ymm13   # ymm13 = alpha * 4
    vbroadcastsd %xmm14, %ymm14   # ymm14 = beta  * 4

    # Loop over i (rows of A and C)
    xorq    %rax, %rax            # i = 0
.L_outer_i:
    cmpq    %r14, %rax
    jge     .L_done_i

    # Pointers for row i
    leaq    (%r15,%rax,8), %rdi   # rdi = C + i*nj (will mul by nj later)
    leaq    (%r8,%rax,8), %rsi    # rsi = A + i*nk

    # Scale C row by beta
    # We'll do this inside the j-loop for the first k iteration? No, do it once before k-loop.
    # Actually, C[i][j] = beta * C[i][j] + sum_k alpha*A[i][k]*B[k][j]
    # So scale C row by beta first.
    xorq    %rbx, %rbx            # j = 0
.L_scale_j:
    cmpq    %r13, %rbx
    jge     .L_scale_done
    # Vectorized beta scaling (4 doubles per iter)
    leaq    (%r15,%rax,8), %rdx
    leaq    (%rdx,%rbx,8), %rdx   # rdx = &C[i][j]
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $4, %rbx
    jmp     .L_scale_j
.L_scale_done:
    # Handle remainder
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .L_k_loop_start
    leaq    (%r15,%rax,8), %rdx
    leaq    (%rdx,%rbx,8), %rdx
.L_scale_rem:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scale_rem

.L_k_loop_start:
    # Loop over k
    xorq    %rbp, %rbp            # k = 0
.L_k_loop:
    cmpq    %r12, %rbp
    jge     .L_done_k

    # Load A[i][k] (scalar) and broadcast to ymm
    vmovsd  (%rsi,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = A[i][k] * 4

    # Loop over j (columns) with vectorization (4 doubles)
    xorq    %rbx, %rbx            # j = 0
.L_j_loop_vec:
    cmpq    %r13, %rbx
    jge     .L_j_loop_vec_done

    # B[k][j] address: B + k*nj + j
    leaq    (%r9,%rbp,8), %rdx
    imulq   %r13, %rdx            # rdx = B + k*nj*8? Wait, r9 is B pointer (bytes), rbp is k, so r9 + k*nj*8 is row k.
    # Actually, B is row-major: B[k][j] at B + (k*nj + j)*8
    # So base = r9 + k*nj*8, then + j*8
    leaq    (%r9,%rbp,8), %r10
    imulq   %r13, %r10            # r10 = B + k*nj*8 (bytes)
    addq    %rbx, %r10            # r10 = &B[k][j] (but rbx is index, need *8)
    # Let's use scaled index addressing
    # B address: r9 + (rbp * nj + rbx) * 8
    # C address: r15 + (rax * nj + rbx) * 8

    # Compute B pointer for this j
    leaq    (%r9,%rbp,8), %rdx
    leaq    (%rdx,%rbx,8), %rdx   # rdx = &B[k][j]  (since r9 is base, rbp*k*8 + rbx*8)
    # Wait: r9 is pointer to double. Element (k,j) is at r9 + (k*nj + j)*8.
    # So r9 + k*nj*8 + j*8.
    # We have r9 in r9. We need k*nj*8. nj is in r13.
    # Better: precompute row pointers for B outside j loop.
    # But k loop is inside. Let's restructure.

    # This is getting messy with registers. Let's use a standard blocking approach or at least clean register allocation.
    # We have 16 GPRs. Let's assign:
    # r14=ni, r13=nj, r12=nk, r15=C, r8=A, r9=B
    # rax=i, rbp=k, rbx=j
    # rdx, rsi, rdi, rcx, r10, r11 free for addressing.

    # For current k, B_row = B + k*nj
    # For current i, C_row = C + i*nj
    # A_ik = A[i][k]

    # Precompute B_row_base = r9 + rbp * r13 * 8
    # Precompute C_row_base = r15 + rax * r13 * 8
    # A_row_base = r8 + rax * r12 * 8
    # But we are inside k loop. Let's compute B_row_base once per k.

    # I will restart the inner loop with better register usage.

    jmp     .L_restart_inner

.L_restart_inner:
    # We are at top of k-loop for fixed i.
    # rbp = k
    # Compute B_row = r9 + rbp * r13 * 8
    movq    %rbp, %rdx
    imulq   %r13, %rdx            # rdx = k * nj
    shlq    $3, %rdx              # rdx = (k*nj)*8
    addq    %r9, %rdx             # rdx = &B[k][0]
    movq    %rdx, %r10            # r10 = B_row_base (save)

    # Compute C_row = r15 + rax * r13 * 8
    movq    %rax, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx
    movq    %rdx, %r11            # r11 = C_row_base

    # Load A[i][k]
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rbp, %rdx
    shlq    $3, %rdx
    vmovsd  (%r8,%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = A[i][k]

    # Vectorized j loop
    xorq    %rbx, %rbx            # j = 0
.L_j_loop_v:
    cmpq    %r13, %rbx
    jge     .L_j_loop_v_done

    # Load B[k][j:j+3]
    vmovupd (%r10,%rbx,8), %ymm1
    # Load C[i][j:j+3]
    vmovupd (%r11,%rbx,8), %ymm2
    # FMA: C = C + A_ik * B
    vfmadd231pd %ymm0, %ymm1, %ymm2
    # Store C
    vmovupd %ymm2, (%r11,%rbx,8)

    addq    $4, %rbx
    jmp     .L_j_loop_v

.L_j_loop_v_done:
    # Remainder loop for j
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .L_next_k

    leaq    (%r10,%rbx,8), %rdx   # B pointer
    leaq    (%r11,%rbx,8), %rsi   # C pointer
.L_j_rem:
    vmovsd  (%rdx), %xmm1         # B[k][j]
    vmovsd  (%rsi), %xmm2         # C[i][j]
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_j_rem

.L_next_k:
    incq    %rbp
    jmp     .L_k_loop

.L_done_k:
    incq    %rax
    jmp     .L_outer_i

.L_done_i:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm

