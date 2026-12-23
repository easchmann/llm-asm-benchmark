    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments: n(rdi), L(rsi), x(rdx), y(rcx)

    cmpq    $0, %rdi
    jle     .L_return

    xorl    %r8d, %r8d      # i = 0

.L_row_loop:
    # r8d = i
    
    # 1. Calculate L pointer (r10) -> L + i*n*8
    movq    %r8, %r9
    imulq   %rdi, %r9       # r9 = i * n
    shlq    $3, %r9         # r9 = i * n * 8
    leaq    (%rsi, %r9), %r10 
    
    # 2. Calculate count (rax) -> i + 1
    leaq    1(%r8), %rax   
    
    # 3. Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # Vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6   # Scalar accumulator (will hold row sum)
    
    # 4. Initialize x-offset (r11) -> 0
    xorl    %r11d, %r11d 

    # 5. Vector Loop (Chunk size 4)
    cmpq    $4, %rax
    jl      .L_scalar_main

.L_vec_loop:
    vmovupd (%r10), %ymm1       # L chunk
    vmovupd (%rdx, %r11), %ymm2 # x chunk
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0 # Accumulate
    
    addq    $32, %r10           # Advance L ptr
    addq    $32, %r11           # Advance x offset
    subq    $4, %rax            # Decrement count
    
    cmpq    $4, %rax
    jge     .L_vec_loop

.L_vec_done:
    # Horizontal sum of ymm0 into xmm6
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6 # Add vector sum to scalar accumulator

.L_scalar_main:
    # rax = remaining count (0..3)
    testq   %rax, %rax
    jz      .L_store_result

.L_scalar_loop:
    vmovsd  (%r10), %xmm1
    vmovsd  (%rdx, %r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    
    addq    $8, %r10
    addq    $8, %r11
    subq    $1, %rax
    jnz     .L_scalar_loop

.L_store_result:
    # y[i] = xmm6
    movq    %r8, %r9
    shlq    $3, %r9             # offset = i * 8
    vmovsd  %xmm6, (%rcx, %r9)

    # Next Row
    incq    %r8
    cmpq    %rdi, %r8
    jl      .L_row_loop

.L_return:
    vzeroupper
    ret
