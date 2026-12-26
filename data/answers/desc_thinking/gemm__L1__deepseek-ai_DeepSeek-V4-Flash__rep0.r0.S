    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)      # alpha
    movsd   %xmm1, -16(%rbp)     # beta

    # Compute alignment for C matrix
    movq    %rcx, %r10
    andq    $15, %r10
    je      .LalignedC
    # Handle misalignment by processing leading elements one at a time
    # First, process leading partial vector for each row
    # Compute how many leading scalar elements to process (0-7)
    movq    %r10, %r11
    negq    %r11
    andq    $15, %r11
    shrq    $3, %r11              # number of doubles to align to 16 bytes
    movq    %r11, %r14

.Lrow_loop:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B
    # We'll keep ni in r15, nj in r13, nk in r12
    movq    %rdi, %r15
    movq    %rsi, %r13
    movq    %rdx, %r12

    # Initialize row counters
    xorq    %r11, %r11            # i = 0

.Li_loop:
    cmpq    %r11, %r15
    jge     .Lend_i

    # Compute base offset for row i of C: i*nj
    movq    %r11, %rax
    imulq   %r13, %rax            # rax = i*nj
    leaq    (%rcx,%rax,8), %r10   # ptr to C[i][0]

    # Apply beta to row i
    movsd   -16(%rbp), %xmm5      # beta
    movq    %r13, %rdx
    xorq    %rdi, %rdi            # j = 0

.Lbeta_loop:
    cmpq    %rdx, %rdi
    jge     .Lbeta_done
    movsd   (%r10,%rdi,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%r10,%rdi,8)
    incq    %rdi
    jmp     .Lbeta_loop

.Lbeta_done:
    # Now compute A[i][k] * B[k][j] for k=0..nk-1
    # Load base pointer for row i of A
    movq    %r11, %rax
    imulq   %r12, %rax            # i*nk
    leaq    (%r8,%rax,8), %r14    # ptr to A[i]
    # We'll accumulate in vector registers per column block

    movq    %r13, %rdx            # nj
    # Process columns in blocks of 4 (AVX2)
    xorq    %rdi, %rdi            # col = 0

.Lcol_loop:
    leaq    -3(%rdx), %rax
    cmpq    %rax, %rdi
    jl      .Lcol_vec

    # Scalar tail processing
    jmp     .Lcol_scalar

.Lcol_vec:
    # Process 4 columns at a time using ymm0-ymm3
    # We'll need to zero ymm vectors for accumulation
    vxorpd  %ymm6, %ymm6, %ymm6  # ymm6 = 0

    # Load current C block (4 doubles)
    vmovupd (%r10,%rdi,8), %ymm4

    # For k loop
    xorq    %rsi, %rsi            # k = 0

.Lk_loop_vec:
    cmpq    %r12, %rsi
    jge     .Lk_done_vec

    # Load A[i][k]
    vbroadcastsd (%r14,%rsi,8), %ymm5   # ymm5 = [a, a, a, a]

    # Load B[k][col..col+3]
    movq    %rsi, %rax
    imulq   %r13, %rax            # k*nj
    leaq    (%r9,%rax,8), %rcx    # ptr to B[k][0]
    vmovupd (%rcx,%rdi,8), %ymm7  # B[k][col..col+3]

    # Multiply and add
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    incq    %rsi
    jmp     .Lk_loop_vec

.Lk_done_vec:
    # Multiply by alpha and store
    vbroadcastsd -8(%rbp), %ymm5  # alpha
    vmulpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rdi,8)

    addq    $4, %rdi
    jmp     .Lcol_loop

.Lcol_scalar:
    # Process remaining columns one at a time
    cmpq    %rdx, %rdi
    jge     .Lcol_done

.Lcol_scalar_loop:
    # Compute C[i][j] for scalar j
    movsd   (%r10,%rdi,8), %xmm4

    xorq    %rsi, %rsi            # k = 0
.Lk_loop_scalar:
    cmpq    %r12, %rsi
    jge     .Lk_done_scalar

    # Load A[i][k]
    movsd   (%r14,%rsi,8), %xmm5
    # Load B[k][j]
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %rcx
    movsd   (%rcx,%rdi,8), %xmm7

    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm4

    incq    %rsi
    jmp     .Lk_loop_scalar

.Lk_done_scalar:
    movsd   -8(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, (%r10,%rdi,8)

    incq    %rdi
    jmp     .Lcol_scalar_loop

.Lcol_done:
    # Next row
    incq    %r11
    jmp     .Li_loop

.Lend_i:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
