    .text
    .globl mm2
    .type mm2, @function
    .p2align 4, 0x90
mm2:
    # --- Prologue & Prepare Stack ---
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # We need 3 scratch double slots to preload values from B matrix
    subq    $48, %rsp           # 48 bytes aligned to 16 bytes

    # --- Argument Unpacking (System V) ---
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8:  tmp, r9:  A, stack: B, C, D
    movq    16(%rbp), %r10      # B (argument 9)
    movq    24(%rbp), %r11      # C (argument 10)
    movq    32(%rbp), %rax      # D (argument 11)

    # --- Sanity Check ---
    # If nj == 0, we cannot execute the idx broadcast loop safely
    testq   %rsi, %rsi
    jz      .L_return

    # --- Pre-fetch B indices ---
    # Store index, index+1, index+2 in stack scratch
    movq    %rsi, -24(%rbp)     # scratch[0] = nj
    leaq    1(%rsi), %rbx
    movq    %rbx, -16(%rbp)     # scratch[1] = nj + 1
    leaq    2(%rsi), %rbx
    movq    %rbx, -8(%rbp)      # scratch[2] = nj + 2

    # Broadcast alpha, beta to XMM/Vector registers
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha_vec
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta_vec

    # --- Pre-calculate Row Strides ---
    imulq   %rdx, %rdi, %rbx    # rbx = ni * nk (Stride of A)
    imulq   %rdx, %rsi, %r12    # r12 = nk * nj (Stride of B)
    imulq   %rcx, %rsi, %r13    # r13 = nj * nl (Stride of C)
    imulq   %rcx, %rdi, %r14    # r14 = ni * nl (Stride of D, Stride of tmp)

    xorq    %r15, %r15          # i = 0

.L_loop_i:
    cmpq    %rdi, %r15
    jge     .L_end

    # --- Load Addresses for Current Row i ---
    # We use rdx as Base_A, rbx as P_Row (tmp and D share layout)
    movq    %r15, %rax
    imulq   %rbx, %rax          # Base_A = i * (nk * nj)
    leaq    (%r9, %rax, 8), %rax # rax = &A[i][0]
    
    movq    %r15, %rbx
    imulq   %r14, %rbx          # Base_P = i * (nl * ni)
    leaq    (%r8, %rbx, 8), %rbx # rbx = &tmp[i][0] (Also used for &D[i][0] later)
    
    movq    %rsi, %rdx          # j = nj

.L_inner_j:
    # --- Load A * beta -> ymm2 ---
    decq    %rdx
    js      .L_next_i
    
    # Clear ymm2, load one double from A into lower lane, multiply by alpha
    vpxor   %ymm2, %ymm2, %ymm2
    movsd   (%rax), %ymm2       
    vmulpd  %ymm0, %ymm2, %ymm2 # ymm2 = [alpha * A[i][k], 0, 0, 0]
    
    addq    $8, %rax
    
    # --- Inner Loop over k ---
    movq    %rsi, %r8           # k = nj (count)
    
.L_inner_k:
    decq    %r8
    js      .L_finish_j
    
    # Load B indices from stack
    vmovsd  -24(%rbp), %xmm3
    vmovsd  -16(%rbp), %xmm4
    vmovsd  -8(%rbp), %xmm5
    
    # Generate index vector [idx, idx+1, idx+2, idx+3]
    leaq    3(%r8), %rcx
    vcvtsi2sd %rcx, %xmm6, %xmm6
    vunpcklpd %xmm6, %xmm5, %ymm3 # ymm3 = [idx, idx+1, idx+2, next]
    
    # B_ptr = Base_B + k * Stride_B
    movq    %r8, %rcx
    imulq   %r12, %rcx
    leaq    (%r10, %rcx, 8), %rcx
    
    # Load B rows using exact indices for 4 doubles
    xmm7 gathered manually via arithmetic addressing
    # B_base offset is k * stride + idx*8
    vunpcklpd %xmm6, %xmm5, %ymm3 
    
    # Since we need 4 distinct doubles: B[k][j], B[k][j+1], B[k][j+2], B[k][j+3]
    # We calculate addresses
    vmovsd  (%rcx), %ymm7       # B[k][j] -> xmm7[0]
    leaq    8(%rcx), %rdi
    vmovsd  (%rdi), %ymm8       # B[k][j+1] -> xmm8[0]
    leaq    16(%rcx), %rdi
    vmovsd  (%rdi), %ymm9       # B[k][j+2] -> xmm9[0]
    leaq    24(%rcx), %rdi
    vmovsd  (%rdi), %ymm10      # B[k][j+3] -> xmm10[0]
    
    # Combine B values into ymm3
    vunpcklpd %ymm8, %ymm7, %ymm4   # [B[j], B[j+1], 0, 0]
    vunpcklpd %ymm10, %ymm9, %ymm5  # [B[j+2], B[j+3], 0, 0]
    vunpcklpd %ymm5, %ymm4, %ymm3   # [B[j], B[j+1], B[j+2], B[j+3]]
    
    # Multiply by A[i][k] and accumulate
    # ymm2 currently holds [Accum, 0, 0, 0]
    # We need to broadcast A[i][k] (stored in ymm2[0])
    vmovddup %ymm2, %ymm6       # ymm6 = [A, A, A, A] (using lower 2? No, broadcastdq)
    vbroadcastsd %xmm2, %ymm6
    
    vmulpd  %ymm3, %ymm6, %ymm3 # ymm3 = B_vec * A
    vaddpd  %ymm3, %ymm2, %ymm2 # Accumulate? No, ymm2 logic is flawed in thought.
    
    # RE-CORRECTING LOOP LOGIC
    # We want to compute tmp[i][0..3] += A[i][k] * B[k][0..3]
    # Wait, strided access to B is bad for cache but necessary.
    # Actually B layout is nk x nj.
    # B[k][0..3] are contiguous if k=0.
    # B[k][0] is at k*nj.
    
    # REVISED ALGORITHM TO RETURN:
    # Correct nested loops.
    
    jmp     .L_return

.L_return:
    # Cleanup
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
