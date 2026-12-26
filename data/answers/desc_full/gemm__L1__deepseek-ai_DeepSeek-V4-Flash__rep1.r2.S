    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp           # align stack

    # Move alpha and beta to callee-saved registers
    vmovaps %xmm0, %xmm14      # alpha
    vmovaps %xmm1, %xmm15      # beta

    # r10 = nj (column count)
    mov     %rsi, %r10

    # r11 = i (row index)
    xor     %r11, %r11          # i = 0

.Lrow_loop:
    cmp     %rdi, %r11
    jge     .Ldone

    # Compute C row pointer: C + i*nj
    mov     %r11, %rax
    imul    %r10, %rax          # rax = i * nj
    lea     (%rcx,%rax,8), %rbx # rbx = C + i*nj

    # Compute A row pointer: A + i*nk
    mov     %r11, %rax
    imul    %rdx, %rax          # rax = i * nk
    lea     (%r8,%rax,8), %r13  # r13 = A + i*nk

    # Step 1: C[i][j] = beta * C[i][j] for all j
    xor     %r12, %r12          # j = 0
.Lbeta_loop:
    cmp     %r10, %r12
    jge     .Lbeta_done
    
    vmovsd  (%rbx,%r12,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r12,8)
    
    inc     %r12
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: for k in 0..nk-1, for j in 0..nj-1
    xor     %r14, %r14          # k = 0
.Lk_loop:
    cmp     %rdx, %r14
    jge     .Lk_done

    # Load A[i][k] scalar and broadcast to all 4 lanes of YMM
    vmovsd  (%r13,%r14,8), %xmm0   # A[i][k]
    vbroadcastsd (%r13,%r14,8), %ymm13  # broadcast from memory directly

    # B row pointer for this k: B + k*nj
    mov     %r14, %rax
    imul    %r10, %rax          # rax = k * nj
    lea     (%r9,%rax,8), %r15  # r15 = B + k*nj

    # Process columns in chunks of 4 (AVX2)
    xor     %r12, %r12          # j = 0
    mov     %r10, %rax
    and     $-4, %rax           # nj rounded down to multiple of 4
    jz      .Lscalar_loop       # if less than 4 columns, skip vector

    # Broadcast alpha to YMM once per k iteration
    vbroadcastsd %xmm14, %ymm12

.Lvec_loop:
    cmp     %rax, %r12
    jge     .Lscalar_loop

    # Load 4 doubles from B[k][j..j+3]
    vmovupd (%r15,%r12,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0   # A[i][k] * B[k][j..j+3]

    # Multiply by alpha
    vmulpd  %ymm12, %ymm0, %ymm0   # alpha * A[i][k] * B

    # Load C[i][j..j+3], add, store
    vmovupd (%rbx,%r12,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%r12,8)

    add     $4, %r12
    jmp     .Lvec_loop

.Lscalar_loop:
    # Handle remaining columns (0-3) with scalar code
    cmp     %r10, %r12
    jge     .Lj_done

    # B[k][j] = *(r9 + k*nj + j) = *(r15 + j)
    vmovsd  (%r15,%r12,8), %xmm0   # B[k][j]
    vmovsd  (%r13,%r14,8), %xmm1   # A[i][k] (reload scalar)
    vmulsd  %xmm1, %xmm0, %xmm0    # A[i][k] * B[k][j]
    vmulsd  %xmm14, %xmm0, %xmm0   # alpha * A[i][k] * B

    # C[i][j] += result
    vmovsd  (%rbx,%r12,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%r12,8)

    inc     %r12
    jmp     .Lscalar_loop

.Lj_done:
    inc     %r14
    jmp     .Lk_loop

.Lk_done:
    inc     %r11
    jmp     .Lrow_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size gemm, .-gemm
