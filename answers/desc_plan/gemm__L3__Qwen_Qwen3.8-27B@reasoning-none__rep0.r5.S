    .section .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V AMD64 ABI argument mapping:
    # Integer/Pointer arguments:
    #   %rdi: ni
    #   %rsi: nj
    #   %rdx: nk
    #   %rcx: C
    #   %r8:  A
    #   %r9:  B
    # Floating point arguments:
    #   %xmm0: alpha
    #   %xmm1: beta

    # Save pointers and sizes into callee-saved registers
    movq    %r8,   %r12      # r12 = A
    movq    %r9,   %r13      # r13 = B
    movq    %rcx,  %r14      # r14 = C
    movq    %rdi,  %r15      # r15 = ni
    movq    %rdx,  %rbx      # rbx  = nk
    movq    %rsi,  %r11      # r11  = nj

    # Compute stride for B: nj * 8
    imulq   $8, %r11         # r11 = nj * 8 (stride_B)

    # We need a register for the i-loop counter and one for j-loop and k-loop counters.
    # Callee saved: rbx, rbp, r12, r13, r14, r15.
    # We used rbx (nk), r12 (A), r13 (B), r14 (C), r15 (ni).
    # r11 is now nj*8, but we need original nj for loop bounds.
    # Let's re-map:
    # r12: A
    # r13: B
    # r14: C
    # r15: ni
    # rbx: nk
    # rbp: nj (original)
    # r11: stride_B (nj * 8)

    movq    %rsi, %rbp       # rbp = nj (restore original for bounds)
    movq    %rsi, %r11
    imulq   $8, %r11         # r11 = stride_B

    # Save alpha and beta in YMM registers
    # alpha is in xmm0, beta in xmm1
    # We need them broadcast to YMM for the final update
    # Let's use ymm2 for alpha, ymm3 for beta
    vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3  # ymm3 = beta
    vzeroupper

    # Outer loop: i = 0 to ni - 1
    # We need a register for i. Let's use r10 (caller-saved).
    xorl    %r10d, %r10d     # i = 0

loop_i:
    cmpq    %r15, %r10
    jge     end_i

    # Calculate base pointers for row i
    # A_row = A + i * nk * 8
    # C_row = C + i * nj * 8 = C + i * stride_B (since stride_B = nj * 8)
    
    # A_row pointer
    movq    %r10, %rax
    imulq   %rbx, %rax       # rax = i * nk
    shlq    $3, %rax         # rax = i * nk * 8
    addq    %r12, %rax       # rax = A + i * nk * 8
    movq    %rax, %r8        # r8 = A_row pointer (scratch)

    # C_row pointer
    movq    %r10, %rax
    imulq   %r11, %rax       # rax = i * stride_B
    addq    %r14, %rax       # rax = C + i * stride_B
    movq    %rax, %r9        # r9 = C_row pointer (scratch)

    # Inner loop: j = 0 to nj - 1
    # Process 4 columns at a time using AVX
    # j is stored in rdi (scratch)
    xorl    %edi, %edi       # j = 0

vec_j_loop:
    # Check if we can process 4 columns: j + 4 <= nj
    leaq    4(%rdi), %rax
    cmpq    %rbp, %rax       # rbp = nj
    jg      end_vec_j

    # Setup pointers for k-loop
    # A_ptr = A_row
    # B_ptr = B + j * 8
    # C_ptr = C_row + j * 8
    
    movq    %r8, %rax        # rax = A_ptr
    # B_ptr = r13 (B) + j * 8
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r13, %rdx       # rdx = B_ptr
    # C_ptr = r9 (C_row) + j * 8
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %r9, %rcx        # rcx = C_ptr

    # Initialize accumulator ymm0 to 0
    vpxor   %ymm0, %ymm0, %ymm0

    # k-loop: k = 0 to nk - 1
    # k is stored in rsi (scratch)
    xorl    %esi, %esi       # k = 0

    # If nk == 0, skip loop (but problem says nk >= 1, so not strictly needed, but safe)
    testq   %rbx, %rbx
    je      end_k_vec

k_loop_vec:
    # Load A[i][k] (scalar double)
    vmovsd  (%rax), %xmm1
    # Broadcast to YMM
    vbroadcastsd %xmm1, %ymm1
    # Load B[k][j..j+3] (4 doubles)
    vmovupd (%rdx), %ymm4
    # Multiply
    vmulpd  %ymm1, %ymm4, %ymm4
    # Accumulate
    vaddpd  %ymm0, %ymm4, %ymm0

    # Increment pointers
    addq    $8, %rax         # A_ptr += 8
    addq    %r11, %rdx       # B_ptr += stride_B
    incq    %rsi             # k++
    
    # Check loop condition
    cmpq    %rbx, %rsi
    jl      k_loop_vec

end_k_vec:
    # Update C[i][j..j+3] = beta * C[i][j..j+3] + alpha * acc
    vmovupd (%rcx), %ymm1    # Load old C values
    vmulpd  %ymm3, %ymm1, %ymm1  # ymm1 = beta * C_old
    vmulpd  %ymm2, %ymm0, %ymm0  # ymm0 = alpha * acc
    vaddpd  %ymm1, %ymm0, %ymm0  # ymm0 = beta * C_old + alpha * acc
    vmovupd %ymm0, (%rcx)    # Store back to C
    vzeroupper

    # Next j block
    addq    $4, %rdi
    jmp     vec_j_loop

end_vec_j:
    # Handle remaining columns (scalar)
    # rdi holds the current j index (start of remainder)
    
scalar_j_loop:
    cmpq    %rdi, %rbp       # if j >= nj, exit
    jge     end_i_increment

    # Setup pointers for scalar column j
    # A_ptr = A_row (r8)
    # B_ptr = B + j * 8
    # C_ptr = C_row + j * 8
    
    movq    %r8, %rax        # rax = A_ptr
    movq    %rdi, %rdx
    shlq    $3, %rdx
    addq    %r13, %rdx       # rdx = B_ptr
    movq    %rdi, %rcx
    shlq    $3, %rcx
    addq    %r9, %rcx        # rcx = C_ptr

    # Initialize scalar accumulator xmm0 to 0
    vpxor   %xmm0, %xmm0, %xmm0

    # k-loop: k = 0 to nk - 1
    xorl    %esi, %esi       # k = 0
    testq   %rbx, %rbx
    je      end_k_scalar

k_loop_scalar:
    vmovsd  (%rax), %xmm1    # Load A[i][k]
    vmovsd  (%rdx), %xmm2    # Load B[k][j]
    vmulpd  %xmm1, %xmm2, %xmm2  # xmm2 = A * B
    vaddpd  %xmm0, %xmm2, %xmm0  # xmm0 += A * B

    addq    $8, %rax
    addq    %r11, %rdx
    incq    %rsi
    
    cmpq    %rbx, %rsi
    jl      k_loop_scalar

end_k_scalar:
    # Update C[i][j] = beta * C[i][j] + alpha * acc
    vmovsd  (%rcx), %xmm1    # Load old C value
    vmulpd  %xmm1, %xmm3, %xmm1  # xmm1 = beta * C_old (xmm3 is lower 64 bits of ymm3)
    vmulpd  %xmm0, %xmm2, %xmm0  # xmm0 = alpha * acc (xmm2 is lower 64 bits of ymm2)
    vaddpd  %xmm1, %xmm0, %xmm0  # xmm0 = beta * C_old + alpha * acc
    vmovsd  %xmm0, (%rcx)    # Store back to C
    vzeroupper

    addq    $1, %rdi
    jmp     scalar_j_loop

end_i_increment:
    incq    %r10
    jmp     loop_i

end_i:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemm, .-gemm
