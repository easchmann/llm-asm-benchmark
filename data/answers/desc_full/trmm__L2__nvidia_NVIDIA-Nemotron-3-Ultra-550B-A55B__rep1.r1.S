.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = m (long)
    #   rsi = n (long)
    #   xmm0 = alpha (double)
    #   rdx = A (const double*)
    #   rcx = B (double*)

    movq    %rdi, %rbx            # rbx = m
    movq    %rsi, %r12            # r12 = n
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 copies)
    movq    %rdx, %r13            # r13 = A base
    movq    %rcx, %r14            # r14 = B base

    # Compute strides in bytes
    movq    %rbx, %rbp
    shlq    $3, %rbp              # rbp = A_stride = m * 8
    movq    %r12, %r15
    shlq    $3, %r15              # r15 = B_stride = n * 8

    # Precompute n_vec = largest multiple of 4 <= n
    movq    %r12, %r10
    andq    $-4, %r10             # r10 = n_vec

    # Initialize running pointers for row i of B and column i of A
    movq    %r14, %r8             # r8 = curr_B_row = B
    movq    %r13, %r9             # r9 = curr_A_col = A
    xorq    %rdi, %rdi            # rdi = i = 0

.Louter_loop:
    cmpq    %rbx, %rdi
    jge     .Louter_done

    # Compute base_A_start = curr_A_col + (i+1)*A_stride
    # Compute base_B_start = curr_B_row + (i+1)*B_stride
    movq    %rdi, %rax
    incq    %rax                  # rax = i+1

    movq    %rax, %rdx
    imulq   %rbp, %rdx            # rdx = (i+1)*A_stride
    addq    %r9, %rdx             # rdx = base_A_start
    movq    %rdx, %r11            # r11 = base_A_start

    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = (i+1)*B_stride
    addq    %r8, %rcx             # rcx = base_B_start
    movq    %rcx, %r14            # r14 = base_B_start (saved in callee-saved reg)

    # Vectorized loop over columns (chunks of 4)
    xorq    %rsi, %rsi            # rsi = j_chunk = 0
.Lvec_loop:
    cmpq    %r10, %rsi
    jge     .Lvec_done

    # Load accumulator = B[i, j_chunk:j_chunk+4]
    vmovupd (%r8, %rsi, 8), %ymm1

    # Initialize k-loop pointers
    movq    %r11, %rdx            # ptr_A = base_A_start
    movq    %r14, %rcx            # ptr_B = base_B_start

    # k_count = m - i - 1
    movq    %rbx, %rax
    subq    %rdi, %rax
    decq    %rax                  # rax = k_count
    jle     .Lk_loop_done         # skip if no k iterations

    # Use rax as k_counter
.Lk_loop:
    # Load a = A[k, i] (scalar)
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = broadcast(a)

    # Load b = B[k, j_chunk:j_chunk+4]
    vmovupd (%rcx, %rsi, 8), %ymm3

    # accumulator += a * b
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Advance pointers
    addq    %rbp, %rdx            # ptr_A += A_stride
    addq    %r15, %rcx            # ptr_B += B_stride

    decq    %rax
    jne     .Lk_loop

.Lk_loop_done:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result
    vmovupd %ymm1, (%r8, %rsi, 8)

    addq    $4, %rsi
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar remainder loop for columns n_vec .. n-1
.Lscalar_loop:
    cmpq    %r12, %rsi
    jge     .Lscalar_done

    # Load accumulator = B[i, rsi]
    vmovsd  (%r8, %rsi, 8), %xmm1

    # k-loop for scalar
    movq    %r11, %rdx            # ptr_A = base_A_start
    movq    %r14, %rcx            # ptr_B = base_B_start

    movq    %rbx, %rax
    subq    %rdi, %rax
    decq    %rax                  # k_count
    jle     .Lscalar_k_done

    # Use rax as k_counter
.Lscalar_k_loop:
    vmovsd  (%rdx), %xmm2         # a
    vmovsd  (%rcx, %rsi, 8), %xmm3 # b
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    %rbp, %rdx
    addq    %r15, %rcx
    decq    %rax
    jne     .Lscalar_k_loop

.Lscalar_k_done:
    vmulsd  %xmm0, %xmm1, %xmm1   # multiply by alpha
    vmovsd  %xmm1, (%r8, %rsi, 8) # store

    incq    %rsi
    jmp     .Lscalar_loop

.Lscalar_done:
    # Advance to next row/column
    addq    %r15, %r8             # curr_B_row += B_stride
    addq    $8, %r9               # curr_A_col += 8
    incq    %rdi
    jmp     .Louter_loop

.Louter_done:
    vzeroupper                    # clean AVX state

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
