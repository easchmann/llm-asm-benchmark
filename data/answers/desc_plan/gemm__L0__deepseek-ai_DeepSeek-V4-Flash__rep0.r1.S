    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    # Save alpha and beta in callee-saved XMM registers
    vmovsd  %xmm0, %xmm6        # save alpha
    vmovsd  %xmm1, %xmm7        # save beta
    
    # Move size arguments to callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    
    # Compute strides
    imulq   $8, %r12, %r14      # r14 = nj*8 (row stride for C and B)
    imulq   $8, %r13, %r15      # r15 = nk*8 (row stride for A)
    
    # Save B pointer in rbp
    movq    %r9, %rbp           # rbp = B base pointer
    
    # Set up initial C and A pointers
    movq    %rcx, %r10          # r10 = C row pointer (current)
    movq    %r8, %r11           # r11 = A row pointer (current)
    
    # Broadcast alpha and beta for vector operations
    vbroadcastsd %xmm6, %ymm6   # ymm6 = alpha broadcast
    vbroadcastsd %xmm7, %ymm7   # ymm7 = beta broadcast
    
    # Main i loop
    xorq    %r8, %r8            # i = 0
.Li_loop:
    cmpq    %rbx, %r8
    jge     .Lend_i
    
    # ---- Beta scaling loop ----
    # Calculate number of full AVX vectors (nj/4) and remainder (nj%4)
    movq    %r12, %rax          # rax = nj
    sarq    $2, %rax            # rax = nj/4
    movq    %r12, %r9           # r9 = nj
    andq    $3, %r9             # r9 = nj%4
    
    # Scale C row by beta
    movq    %r10, %rdx          # rdx = current C position
    xorq    %rcx, %rcx          # vector index = 0
    
.Lbeta_vec_loop:
    cmpq    %rax, %rcx
    jge     .Lbeta_vec_done
    
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    
    addq    $32, %rdx
    incq    %rcx
    jmp     .Lbeta_vec_loop
    
.Lbeta_vec_done:
    # Handle scalar remainder
    xorq    %rcx, %rcx          # remainder index = 0
    
.Lbeta_rem_loop:
    cmpq    %r9, %rcx
    jge     .Lbeta_rem_done
    
    movsd   (%rdx), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rdx)
    
    addq    $8, %rdx
    incq    %rcx
    jmp     .Lbeta_rem_loop
    
.Lbeta_rem_done:
    
    # ---- K loop ----
    xorq    %rdx, %rdx          # k = 0
    
.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Lend_k
    
    # Load A[i*nk + k] and multiply by alpha
    movsd   (%r11,%rdx,8), %xmm0   # xmm0 = A[i*nk + k]
    vmulsd  %xmm6, %xmm0, %xmm0    # xmm0 = alpha * A[i*nk + k]
    vbroadcastsd %xmm0, %ymm8      # ymm8 = broadcast a_scaled
    
    # Compute B row pointer: B + k*nj*8
    movq    %r14, %rax              # rax = nj*8
    imulq   %rdx, %rax              # rax = k*nj*8
    leaq    (%rbp,%rax), %rsi       # rsi = B + k*nj*8
    
    # Inner j loop - vector part
    # Use rbx/r12/r13 as counters since we saved them, but we need care
    # Save current values we need across the inner loop
    # We need: nj/4 for full vectors, nj%4 for remainder
    # Use stack to temporarily store these values
    subq    $16, %rsp               # allocate space for two values
    movq    %r12, %rax
    sarq    $2, %rax
    movq    %rax, (%rsp)            # store nj/4
    movq    %r12, %rax
    andq    $3, %rax
    movq    %rax, 8(%rsp)           # store nj%4
    
    # Reset C pointer to start of row for this k iteration
    movq    %r10, %rdi              # rdi = C row start
    xorq    %rcx, %rcx              # vector index = 0
    movq    (%rsp), %rax            # load nj/4
    
.Linner_vec_loop:
    cmpq    %rax, %rcx
    jge     .Linner_vec_done
    
    vmovupd (%rsi), %ymm0           # load B vector
    vmovupd (%rdi), %ymm1           # load C vector
    vfmadd231pd %ymm8, %ymm0, %ymm1 # C = C + a_scaled * B
    vmovupd %ymm1, (%rdi)           # store C
    
    addq    $32, %rsi
    addq    $32, %rdi
    incq    %rcx
    jmp     .Linner_vec_loop
    
.Linner_vec_done:
    # Handle scalar remainder
    xorq    %rcx, %rcx              # remainder index = 0
    movq    8(%rsp), %r9            # load nj%4
    
.Linner_rem_loop:
    cmpq    %r9, %rcx
    jge     .Linner_rem_done
    
    movsd   (%rsi), %xmm0           # load B scalar
    movsd   (%rdi), %xmm1           # load C scalar
    vfmadd231sd %xmm8, %xmm0, %xmm1 # C = C + a_scaled * B
    movsd   %xmm1, (%rdi)           # store C
    
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rcx
    jmp     .Linner_rem_loop
    
.Linner_rem_done:
    
    addq    $16, %rsp               # deallocate stack space
    
    # Advance k
    incq    %rdx
    jmp     .Lk_loop
    
.Lend_k:
    # Advance to next i: update C and A row pointers
    addq    %r14, %r10              # C += nj*8
    addq    %r15, %r11              # A += nk*8
    
    incq    %r8                     # i++
    jmp     .Li_loop
    
.Lend_i:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
