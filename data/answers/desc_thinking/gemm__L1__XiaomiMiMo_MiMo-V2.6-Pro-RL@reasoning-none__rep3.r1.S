    .text
    .globl gemm
    .type gemm, @function

# Function arguments under System V AMD64 ABI:
# rdi = ni (long)
# rsi = nj (long)
# rdx = nk (long)
# xmm0 = alpha (double)
# xmm1 = beta (double)
# rcx = C (double*)
# r8 = A (const double*)
# r9 = B (const double*)

gemm:
    # Prologue: Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move pointers to callee-saved registers to free up rcx, r8, r9 for counters
    movq    %rcx, %r12          # r12 = C
    movq    %r8,  %r13          # r13 = A
    movq    %r9,  %r14          # r14 = B

    # Move long arguments to callee-saved registers
    movq    %rdi, %r15          # r15 = ni
    movq    %rsi, %rbx          # rbx = nj
    movq    %rdx, %rbp          # rbp = nk

    # Store alpha in a preserved XMM register
    movsd   %xmm0, %xmm10       # xmm10 = alpha

    # Calculate B row size in bytes (nj * 8) and store in rbp (we no longer need nk in rbp if we store it differently)
    # Let's keep nk in rbp, and calc nj*8 in rdi (scratch/nj*8)
    movq    %rbx, %rdi
    salq    $3, %rdi            # rdi = nj * 8

    # Loop i from 0 to ni-1
    xorq    %r9, %r9            # i = 0
.Li_loop:
    cmpq    %r15, %r9
    jge     .Li_end

    # Calculate C row pointer (Ctemp) in r11
    movq    %r9, %r11
    imulq   %rdi, %r11          # r11 = i * (nj * 8)
    addq    %r12, %r11          # r11 = C + offset

    # Calculate A row pointer (Atemp) in r10
    movq    %r9, %r10
    salq    $3, %r10            # i * 8
    imulq   %rbp, %r10          # (i * 8) * nk
    addq    %r13, %r10          # r10 = A + offset

    # Initialize B pointer (Btemp) in rsi
    movq    %r14, %rsi          # rsi = B

    # --- Phase 1: Scale C row by beta ---
    movq    %rbx, %rcx          # Loop counter = nj
    movq    %r11, %rdx          # Pointer to current element in C
    
.Lscale_loop:
    testq   %rcx, %rcx
    jz      .Lscale_end
    movsd   (%rdx), %xmm0       # xmm0 = C[i][j]
    mulsd   %xmm1, %xmm0        # xmm0 *= beta
    movsd   %xmm0, (%rdx)       # Store back
    addq    $8, %rdx            # Next element
    decq    %rcx
    jmp     .Lscale_loop
.Lscale_end:

    # --- Phase 2: Accumulate A[i][k] * B[k][j] ---
    movq    %rbp, %r8           # k loop counter (nk)
    
.Lk_loop:
    testq   %r8, %r8
    jz      .Lk_end

    # Load A[i][k] and compute alpha * A[i][k]
    movsd   (%r10), %xmm0       # xmm0 = A[i][k]
    mulsd   %xmm10, %xmm0       # xmm0 = alpha * A[i][k]
    
    # Inner loop j from 0 to nj-1
    movq    %rbx, %rcx          # j loop counter (nj)
    movq    %r11, %rdx          # Reset C pointer to start of row
    
    # Check if nj >= 4
    cmpq    $4, %rcx
    jl      .Lj_scalar

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_scalar

    # Broadcast scalar value to ymm1
    vbroadcastsd %xmm0, %ymm1   # ymm1 = scalar * 4
    
    # Load 4 doubles from B
    vmovupd (%rsi), %ymm2       # ymm2 = B[k][j..j+3]
    
    # Load 4 doubles from C
    vmovupd (%rdx), %ymm3       # ymm3 = C[i][j..j+3]
    
    # Multiply and Add: C += scalar * B
    vfmadd231pd %ymm2, %ymm1, %ymm3 # ymm3 = ymm3 + (ymm2 * ymm1)
    
    # Store back to C
    vmovupd %ymm3, (%rdx)
    
    # Increment pointers and counter
    addq    $32, %rdx           # C += 4 * 8
    addq    $32, %rsi           # B += 4 * 8
    subq    $4, %rcx
    
    jmp     .Lj_vec

.Lj_scalar:
    testq   %rcx, %rcx
    jz      .Lj_end

    # Load B
    movsd   (%rsi), %xmm2       # xmm2 = B[k][j]
    mulsd   %xmm0, %xmm2        # xmm2 = scalar * B[k][j]
    
    # Load C
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)
    
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lj_scalar

.Lj_end:
    # Advance A pointer
    addq    $8, %r10            # A[i][k+1]
    
    # Advance B pointer for next k
    # rdi contains nj * 8
    addq    %rdi, %rsi          # B pointer += nj * 8
    
    decq    %r8                 # k--
    jmp     .Lk_loop

.Lk_end:
    # Advance i
    incq    %r9                 # i++
    jmp     .Li_loop

.Li_end:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
