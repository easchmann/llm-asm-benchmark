# trmm.s
# void trmm(long m, long n, double alpha, const double *A, double *B)
# x86-64 Linux, System V calling convention
# B_new = alpha * (A^T * B_old)
# A is m x m unit lower triangular
# B is m x n

    .text
    .globl trmm
    .p2align 4

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # 40 bytes: 32 for ymm6/ymm7, 8 for alpha
    subq    $40, %rsp

    # Save callee-saved YMM registers
    vmovapd %ymm6, 24(%rsp)
    vmovapd %ymm7, 40(%rsp)

    # Save arguments
    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B

    # Store alpha on stack for scalar use in remainder loop
    movsd   %xmm0, -8(%rbp)   # alpha at -8(%rbp)

    # Broadcast alpha to ymm3
    # We need to broadcast the scalar in xmm0 to all 4 lanes of ymm3.
    # vmovddup ymm, xmm is AVX2.
    vmovddup %ymm3, %xmm0

    # Check for trivial cases (m or n <= 0, though problem says >=1)
    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # Precompute strides in bytes
    # stride_A = m * 8
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # rbx = m * 8

    # stride_B = n * 8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n * 8

    # Outer loop over rows i = 0 to m-1
    xorq    %rcx, %rcx        # rcx = i

.L_i_loop:
    cmpq    %r14, %rcx
    jge     .L_done

    # Calculate number of vector chunks (4 doubles each)
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8         # r8 = n / 4

    # Inner loop over vector chunks j_chunk = 0 to r8-1
    xorq    %r9, %r9          # r9 = j_chunk

.L_j_loop:
    cmpq    %r8, %r9
    jge     .L_rem

    # j_byte_offset = j_chunk * 4 doubles * 8 bytes/double = j_chunk * 32
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %r11        # r11 = j_byte_offset

    # Compute base address for B[i] row + j_offset
    # Addr = B + i * (n * 8) + j_byte_offset
    # i = rcx, n*8 = r10
    # We can use lea with scaling if n*8 fits? No, r10 is a value, not a scale.
    # We need to multiply i by stride_B.
    # movq rcx, rax; mulq r10... wait, r10 is n*8.
    # Better: lea reg, [base + index*scale]
    # We have base B (r13). Index i. Scale?
    # leaq (%r13, %rcx, 8), %rax would give B + i*8. We need B + i*(n*8).
    # So we must multiply i * n * 8.
    
    movq    %rcx, %rax
    imulq   %r10, %rax        # rax = i * stride_B
    leaq    (%r13, %rax, 1), %rax  # rax = B + i*stride_B
    addq    %r11, %rax        # rax = &B[i][j_chunk*4]
    
    movq    %rax, %rdi        # rdi = store address
    vmovapd (%rax), %ymm0     # ymm0 = B[i][j ... j+3]

    # Initialize k loop: k starts at i+1
    leaq    1(%rcx), %rsi     # rsi = k = i + 1
    cmpq    %r14, %rsi
    jge     .L_store

    # Compute &A[k][i] for k = i+1
    # A is m x m. Element (k, i) is at k*m + i.
    # Byte offset = (k*m + i) * 8
    # We can compute k * stride_A + i * 8
    # stride_A = rbx (m*8)
    
    movq    %rsi, %rax
    imulq   %rbx, %rax        # rax = k * stride_A
    leaq    (%r12, %rax, 1), %rax # rax = A + k*stride_A
    leaq    (%rcx, $8), %r10_tmp   # Can't use r10, it's stride_B. Use another reg or compute inline.
    # Let's use a temp. rdx is free?
    # rdx is not used yet in this scope.
    movq    %rcx, %rdx
    shlq    $3, %rdx          # rdx = i * 8
    addq    %rdx, %rax        # rax = &A[k][i]

    # Compute &B[k][j_offset] for k = i+1
    # B is m x n. Element (k, j) is at k*n + j.
    # Byte offset = k * stride_B + j_byte_offset
    # stride_B = r10
    
    movq    %rsi, %rdx
    imulq   %r10, %rdx        # rdx = k * stride_B
    leaq    (%r13, %rdx, 1), %rdx # rdx = B + k*stride_B
    addq    %r11, %rdx        # rdx = &B[k][j_chunk*4]

.L_k_loop:
    # Load A[k][i] and broadcast
    vmovddup (%rax), %ymm2    # ymm2 = [A[k][i], ...]
    
    # Load B[k][j ... j+3]
    vmovapd  (%rdx), %ymm1    # ymm1 = B[k][j ... j+3]
    
    # Multiply and accumulate
    vmulpd   %ymm2, %ymm1, %ymm1 # ymm1 = A[k][i] * B[k][...]
    vaddpd   %ymm1, %ymm0, %ymm0 # ymm0 += ymm1
    
    # Update pointers
    addq     %rbx, %rax       # A ptr += stride_A
    addq     %r10, %rdx       # B ptr += stride_B
    incq     %rsi             # k++
    
    cmpq     %r14, %rsi
    jl       .L_k_loop

.L_store:
    # Multiply by alpha
    vmulpd   %ymm3, %ymm0, %ymm0 # ymm0 = alpha * ymm0
    
    # Store back to B[i][j ... j+3]
    vmovapd  %ymm0, (%rdi)
    
    incq     %r9              # j_chunk++
    jmp      .L_j_loop

.L_rem:
    # Handle remainder columns
    # Start index = (n / 4) * 4
    movq    %r8, %rax
    shlq    $2, %rax
    movq    %rax, %r9         # r9 = j (column index)

.L_rem_loop:
    cmpq    %r15, %r9
    jge     .L_next_i

    # Compute &B[i][j]
    # Addr = B + i * stride_B + j * 8
    movq    %rcx, %rax
    imulq   %r10, %rax        # rax = i * stride_B
    leaq    (%r13, %rax, 1), %rax
    movq    %r9, %rdx
    shlq    $3, %rdx          # rdx = j * 8
    addq    %rdx, %rax        # rax = &B[i][j]
    
    movsd   (%rax), %xmm0     # xmm0 = B[i][j]
    movq    %rax, %rbp        # Save store address in rbp (frame pointer is pushed, so using it as general reg here is strictly illegal but common in tight loops if careful. However, we have rbp saved. It's safer to use another reg or stack. Let's use rdi? rdi was store addr. rdx is free.)
    # Let's use rdi to save the store address to avoid clobbering rbp.
    movq    %rax, %rdi        # rdi = store addr

    # Initialize k loop
    leaq    1(%rcx), %r11     # r11 = k
    cmpq    %r14, %r11
    jge     .L_end_k_rem

.L_k_rem:
    # Compute &A[k][i]
    # Addr = A + k * stride_A + i * 8
    movq    %r11, %rax
    imulq   %rbx, %rax        # rax = k * stride_A
    leaq    (%r12, %rax, 1), %rax
    movq    %rcx, %rdx
    shlq    $3, %rdx          # rdx = i * 8
    addq    %rdx, %rax        # rax = &A[k][i]

    # Compute &B[k][j]
    # Addr = B + k * stride_B + j * 8
    movq    %r11, %rdx
    imulq   %r10, %rdx        # rdx = k * stride_B
    leaq    (%r13, %rdx, 1), %rdx
    movq    %r9, %r10         # r10 was stride_B. We need j*8. Let's use r11? No r11 is k.
    # Let's recompute j*8 in a temp. rsi is free?
    movq    %r9, %rsi
    shlq    $3, %rsi          # rsi = j * 8
    addq    %rsi, %rdx        # rdx = &B[k][j]

    # Multiply and accumulate
    movsd   (%rax), %xmm1     # xmm1 = A[k][i]
    mulsd   (%rdx), %xmm1     # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0      # xmm0 += xmm1

    incq    %r11              # k++
    cmpq    %r14, %r11
    jl      .L_k_rem

.L_end_k_rem:
    # Multiply by alpha
    # alpha is at -8(%rbp)
    mulsd   -8(%rbp), %xmm0   # xmm0 = alpha * xmm0
    
    # Store
    movsd   %xmm0, (%rdi)     # Store to B[i][j]

    incq    %r9               # j++
    jmp     .L_rem_loop

.L_next_i:
    incq    %rcx              # i++
    jmp     .L_i_loop

.L_done:
    vzeroupper
    
    # Restore YMM registers
    vmovapd 40(%rsp), %ymm7
    vmovapd 24(%rsp), %ymm6
    
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
