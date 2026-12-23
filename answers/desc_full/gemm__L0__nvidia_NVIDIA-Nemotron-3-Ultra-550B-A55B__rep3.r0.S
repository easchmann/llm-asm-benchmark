.globl gemm
.type gemm, @function
gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # C
    movq    %r8,  %r14        # A
    movq    %r9,  %r15        # B

    # Broadcast beta and alpha to YMM registers
    vbroadcastsd  %xmm1, %ymm2        # beta
    vbroadcastsd  %xmm0, %ymm3        # alpha

    # ------------------------------------------------------------
    # Step 1: Scale C by beta (C *= beta)
    # ------------------------------------------------------------
    # total_elements = ni * nj
    movq    %rbx, %rax
    mulq    %rbp                # rax = ni * nj
    movq    %rax, %rcx          # total elements
    shrq    $2, %rcx            # vector count (4 doubles per vector)
    movq    %r13, %rdi          # C pointer
    xorq    %rsi, %rsi          # vector index

    testq   %rcx, %rcx
    jz      .Lscale_scalar

.Lscale_vector:
    vmovupd (%rdi,%rsi,8), %ymm0        # load 4 doubles (32 bytes)
    vmulpd  %ymm2, %ymm0, %ymm0         # multiply by beta
    vmovupd %ymm0, (%rdi,%rsi,8)        # store
    incq    %rsi
    cmpq    %rcx, %rsi
    jne     .Lscale_vector

.Lscale_scalar:
    # Handle remainder elements (rcx*4 to total-1)
    leaq    (%rcx,%rcx,2), %rsi         # rsi = rcx * 4 (since each vector is 4 elements, but we used rsi as vector index, so element index = rsi*4)
    # Actually rsi is vector index, so element index = rsi * 4. But after loop, rsi == rcx.
    # So element index = rcx * 4.
    cmpq    %rax, %rsi
    jge     .Lscale_done

.Lscale_scalar_loop:
    movsd   (%rdi,%rsi,8), %xmm0
    mulsd   %xmm1, %xmm0                # xmm1 = beta
    movsd   %xmm0, (%rdi,%rsi,8)
    incq    %rsi
    cmpq    %rax, %rsi
    jne     .Lscale_scalar_loop

.Lscale_done:

    # ------------------------------------------------------------
    # Step 2: Matrix multiplication C += alpha * A * B
    # ------------------------------------------------------------
    # Precompute vector_count = nj / 4
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx
    movq    %rax, %r11        # r11 = vector_count (nj/4)

    # Outer loop over i (rows of A and C)
    xorq    %rdi, %rdi        # i = 0

.Li_loop:
    cmpq    %rbx, %rdi
    jge     .Li_loop_end

    # rowC = C + i * nj * 8
    movq    %rdi, %rax
    mulq    %rbp
    leaq    (%r13,%rax,8), %r8    # r8 = rowC

    # rowA = A + i * nk * 8
    movq    %rdi, %rax
    mulq    %r12
    leaq    (%r14,%rax,8), %r9    # r9 = rowA

    # Inner loop over k
    xorq    %rsi, %rsi        # k = 0

.Lk_loop:
    cmpq    %r12, %rsi
    jge     .Lk_loop_end

    # Load a_ik = rowA[k]
    vmovsd  (%r9,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4         # ymm4 = a_ik * alpha

    # rowB = B + k * nj * 8
    movq    %rsi, %rax
    mulq    %rbp
    leaq    (%r15,%rax,8), %r10         # r10 = rowB

    # Vectorized loop over j (4 doubles per iteration)
    xorq    %rcx, %rcx        # j_vector = 0
    testq   %r11, %r11
    jz      .Lscalar_j_loop

.Lvector_j_loop:
    vmovupd (%r10,%rcx,8), %ymm0        # load 4 elements from B
    vmulpd  %ymm4, %ymm0, %ymm0         # multiply by a_ik*alpha
    vmovupd (%r8,%rcx,8), %ymm1         # load 4 elements from C
    vaddpd  %ymm0, %ymm1, %ymm1         # accumulate
    vmovupd %ymm1, (%r8,%rcx,8)         # store back to C
    incq    %rcx
    cmpq    %r11, %rcx
    jne     .Lvector_j_loop

.Lscalar_j_loop:
    # Remainder elements: j from rcx*4 to nj-1
    leaq    (%rcx,%rcx,2), %rdx         # rdx = rcx * 4 (element index)
    cmpq    %rbp, %rdx
    jge     .Lj_loop_end

.Lscalar_j_loop_body:
    cmpq    %rbp, %rdx
    jge     .Lj_loop_end
    movsd   (%r10,%rdx,8), %xmm0        # B[k*nj + j]
    mulsd   %xmm4, %xmm0                # multiply by a_ik*alpha (xmm4 is low 64 bits of ymm4)
    movsd   (%r8,%rdx,8), %xmm1         # C[i*nj + j]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%rdx,8)
    incq    %rdx
    jmp     .Lscalar_j_loop_body

.Lj_loop_end:
    incq    %rsi
    jmp     .Lk_loop

.Lk_loop_end:
    incq    %rdi
    jmp     .Li_loop

.Li_loop_end:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
