.section .text
.globl gemm
.type gemm, @function

gemm:
    # System V AMD64 ABI Register Mapping:
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # Stack (after 6 pushes = 48 bytes): [RSP+56] = B

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for persistence
    movq    %rdi, %r15        # r15 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r13        # r13 = nk
    movq    %r8,  %r12        # r12 = C
    movq    %r9,  %rbx        # rbx = A
    movq    56(%rsp), %rbp    # rbp = B

    # Precompute strides in bytes (nj*8, nk*8)
    movq    %r14, %r11        # r11 = nj
    shlq    $3, %r11          # r11 = nj8 (bytes per row of C/B)
    movq    %r13, %r10        # r10 = nk
    shlq    $3, %r10          # r10 = nk8 (bytes per row of A)

    # Broadcast alpha and beta to YMM registers (4 doubles each)
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Check ni > 0
    testq   %r15, %r15
    jle     .Lexit

    xorq    %rdi, %rdi            # rdi = i = 0

.Loop_i:
    # Calculate base pointers for row i of C and A
    # C_i = C + i * nj8
    imulq   %r11, %rdi, %rax
    leaq    (%r12, %rax), %r8     # r8 = C_i (base ptr for C row i)

    # A_i = A + i * nk8
    imulq   %r10, %rdi, %rax
    leaq    (%rbx, %rax), %r9     # r9 = A_i (base ptr for A row i)

    # --- Scale C[i, :] by beta ---
    xorq    %rsi, %rsi            # rsi = j = 0

.Lscale_vec:
    cmpq    %r14, %rsi
    jge     .Lscale_rem
    vmovupd (%r8,%rsi,8), %ymm2   # Load 4 doubles from C
    vmulpd  %ymm1, %ymm2, %ymm2   # Multiply by beta
    vmovupd %ymm2, (%r8,%rsi,8)   # Store back
    addq    $4, %rsi
    jmp     .Lscale_vec

.Lscale_rem:
    # Handle remaining 1-3 elements
    movq    %r14, %rax
    andq    $3, %rax              # rax = nj % 4
    jz      .Lk_loop              # No remainder
    movq    %r14, %rsi
    subq    %rax, %rsi            # rsi = nj - (nj % 4) (start of remainder)

.Lscale_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_loop
    vmovsd  (%r8,%rsi,8), %xmm2   # Load 1 double
    vmulsd  %xmm1, %xmm2, %xmm2   # Multiply by beta (xmm1 holds beta scalar)
    vmovsd  %xmm2, (%r8,%rsi,8)   # Store
    incq    %rsi
    jmp     .Lscale_scalar

    # --- K Loop ---
.Lk_loop:
    xorq    %rcx, %rcx            # rcx = k = 0

.Lk_iter:
    cmpq    %r13, %rcx
    jge     .Lnext_i              # if k >= nk, next i

    # Load A[i,k] and broadcast to YMM3
    vmovsd  (%r9,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3     # ymm3 = A[i,k] * 4

    # B_k = B + k * nj8
    imulq   %r11, %rcx, %rax
    leaq    (%rbp, %rax), %rax    # rax = B_k (base ptr for B row k)

    # --- J Loop (Vectorized) ---
    xorq    %rsi, %rsi            # rsi = j = 0

.Lj_vec:
    cmpq    %r14, %rsi
    jge     .Lj_rem
    vmovupd (%rax,%rsi,8), %ymm4      # Load B[k, j:j+3]
    vmovupd (%r8,%rsi,8), %ymm5       # Load C[i, j:j+3]
    vmulpd  %ymm0, %ymm4, %ymm4       # ymm4 = alpha * B
    vmulpd  %ymm3, %ymm4, %ymm4       # ymm4 = A[i,k] * alpha * B
    vaddpd  %ymm4, %ymm5, %ymm5       # ymm5 = C + ...
    vmovupd %ymm5, (%r8,%rsi,8)       # Store C
    addq    $4, %rsi
    jmp     .Lj_vec

.Lj_rem:
    # Handle remaining 1-3 elements
    movq    %r14, %rdx
    andq    $3, %rdx              # rdx = nj % 4
    jz      .Lk_inc               # No remainder
    movq    %r14, %rsi
    subq    %rdx, %rsi            # rsi = start of remainder

.Lj_scalar:
    cmpq    %r14, %rsi
    jge     .Lk_inc
    vmovsd  (%rax,%rsi,8), %xmm4      # Load B[k,j]
    vmovsd  (%r8,%rsi,8), %xmm5       # Load C[i,j]
    vmulsd  %xmm0, %xmm4, %xmm4       # xmm4 = alpha * B
    vmulsd  %xmm3, %xmm4, %xmm4       # xmm4 = A[i,k] * alpha * B
    vaddsd  %xmm4, %xmm5, %xmm5       # xmm5 = C + ...
    vmovsd  %xmm5, (%r8,%rsi,8)       # Store C
    incq    %rsi
    jmp     .Lj_scalar

.Lk_inc:
    incq    %rcx
    jmp     .Lk_iter

.Lnext_i:
    incq    %rdi
    cmpq    %r15, %rdi
    jl      .Loop_i

.Lexit:
    vzeroupper
    # Restore callee-saved registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
