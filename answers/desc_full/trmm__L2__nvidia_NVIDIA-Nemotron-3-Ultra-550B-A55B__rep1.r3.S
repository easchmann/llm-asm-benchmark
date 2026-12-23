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
    subq    $16, %rsp           # keep 16-byte alignment, reserve spill space if needed

    # Arguments (System V AMD64):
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

    xorq    %rdi, %rdi            # rdi = i = 0

.Louter_loop:
    cmpq    %rbx, %rdi
    jge     .Louter_done

    # curr_B_row = B_base + i * B_stride
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %r14, %rax
    movq    %rax, %r8             # r8 = curr_B_row

    # curr_A_col = A_base + i * 8
    leaq    (%r13,%rdi,8), %r9    # r9 = curr_A_col

    # end_ptr_A = curr_A_col + m * A_stride (one past last element in column)
    movq    %rbx, %rax
    imulq   %rbp, %rax            # rax = m * A_stride
    addq    %r9, %rax
    movq    %rax, %r10            # r10 = end_ptr_A

    # Vector loop over columns (chunks of 4)
    xorq    %rcx, %rcx            # rcx = j_chunk = 0
.Lvec_loop:
    # Compute n_vec = n & -4 on the fly for loop condition
    movq    %r12, %rax
    andq    $-4, %rax
    cmpq    %rax, %rcx
    jge     .Lvec_done

    # Load accumulator = B[i, j_chunk:j_chunk+4]
    vmovupd (%r8, %rcx, 8), %ymm1

    # ptr_A_start = curr_A_col + (i+1) * A_stride
    movq    %rdi, %rsi
    incq    %rsi
    imulq   %rbp, %rsi
    addq    %r9, %rsi             # rsi = ptr_A_start

    # ptr_B_start = B_base + (i+1) * B_stride
    movq    %rdi, %r11
    incq    %r11
    imulq   %r15, %r11
    addq    %r14, %r11            # r11 = ptr_B_start

    # Initialize k-loop pointers
    movq    %rsi, %rdx            # rdx = ptr_A
    movq    %r11, %rax            # rax = ptr_B

.Lk_loop:
    cmpq    %r10, %rdx
    jge     .Lk_loop_done

    # Load a = A[k, i] (scalar) and broadcast
    vmovsd  (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = broadcast(a)

    # Load b = B[k, j_chunk:j_chunk+4]
    vmovupd (%rax, %rcx, 8), %ymm3

    # accumulator += a * b
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Advance pointers
    addq    %rbp, %rdx            # ptr_A += A_stride
    addq    %r15, %rax            # ptr_B += B_stride

    jmp     .Lk_loop

.Lk_loop_done:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result
    vmovupd %ymm1, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar remainder loop for columns n_vec .. n-1
    # rcx now holds j_chunk = n_vec
.Lscalar_loop:
    cmpq    %r12, %rcx
    jge     .Lscalar_done

    # Load accumulator = B[i, rcx]
    vmovsd  (%r8, %rcx, 8), %xmm1

    # Recompute ptr_A_start and ptr_B_start (same as vector loop)
    movq    %rdi, %rsi
    incq    %rsi
    imulq   %rbp, %rsi
    addq    %r9, %rsi             # rsi = ptr_A_start

    movq    %rdi, %r11
    incq    %r11
    imulq   %r15, %r11
    addq    %r14, %r11            # r11 = ptr_B_start

    movq    %rsi, %rdx            # rdx = ptr_A
    movq    %r11, %rax            # rax = ptr_B

.Lscalar_k_loop:
    cmpq    %r10, %rdx
    jge     .Lscalar_k_done

    vmovsd  (%rdx), %xmm2         # a
    vmovsd  (%rax, %rcx, 8), %xmm3 # b
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    %rbp, %rdx
    addq    %r15, %rax
    jmp     .Lscalar_k_loop

.Lscalar_k_done:
    vmulsd  %xmm0, %xmm1, %xmm1   # multiply by alpha
    vmovsd  %xmm1, (%r8, %rcx, 8) # store

    incq    %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    incq    %rdi
    jmp     .Louter_loop

.Louter_done:
    vzeroupper                    # clean AVX state

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
