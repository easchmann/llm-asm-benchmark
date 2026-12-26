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
    movq    %rdx, %r13            # r13 = A base (constant)
    movq    %rcx, %r14            # r14 = B base (constant)

    # Compute strides in bytes
    movq    %rbx, %rbp
    shlq    $3, %rbp              # rbp = A_stride = m * 8
    movq    %r12, %r15
    shlq    $3, %r15              # r15 = B_stride = n * 8

    # Precompute n_vec = largest multiple of 4 <= n
    movq    %r12, %r10
    andq    $-4, %r10             # r10 = n_vec

    # Initialize running pointers for row i of B and column i of A
    movq    %r14, %r8             # r8 = curr_B_row = B + i * B_stride (initially i=0)
    movq    %r13, %r9             # r9 = curr_A_col = A + i * 8 (initially i=0)
    xorq    %rdi, %rdi            # rdi = i = 0

.Louter_loop:
    cmpq    %rbx, %rdi
    jge     .Louter_done

    # Compute ptr_A_start = curr_A_col + (i+1)*A_stride
    # Compute ptr_B_start = B_base + (i+1)*B_stride
    movq    %rdi, %rax
    incq    %rax                  # rax = i+1

    movq    %rax, %rdx
    imulq   %rbp, %rdx            # rdx = (i+1)*A_stride
    addq    %r9, %rdx             # rdx = ptr_A_start
    movq    %rdx, %r11            # r11 = ptr_A_start

    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = (i+1)*B_stride
    addq    %r14, %rcx            # rcx = ptr_B_start (B + (i+1)*B_stride)
    movq    %rcx, %r12            # r12 = ptr_B_start (save in callee-saved, but r12 holds n? We'll use r12 for n, so need another reg)
    # Actually we need to keep n in a register. Let's use r10 for n_vec, but we need n for scalar loop.
    # We have r12 = n originally. We can move n to another register before overwriting.
    # Let's restructure: keep n in rbx? No, rbx = m. We'll use r12 for n, but we need a temp for ptr_B_start.
    # We have r13, r14, r15, rbp, rbx, r12 as callee-saved. r10, r11, r8, r9, rdi, rsi, rax, rcx, rdx are caller-saved.
    # We can use r10 for n_vec, but we also need n for scalar loop. We can keep n in r12 and use a caller-saved reg for ptr_B_start.
    # Let's use rsi for ptr_B_start (since rsi is caller-saved and not used after outer loop starts).
    # But we use rsi for j_chunk in vector loop. We can use rsi for ptr_B_start and then reuse for j_chunk.
    # Better: compute ptr_B_start in a caller-saved reg, say rcx, and then move to rsi for the k-loop? 
    # Actually, in the k-loop we need two running pointers: ptr_A and ptr_B. We can keep ptr_A in r11, ptr_B in r12? But r12 is n.
    # Let's save n in r10? But r10 is n_vec. We can compute n_vec on the fly or keep n in r10 and n_vec in another.
    # Let's keep n in r12, n_vec in r10. Use r11 for ptr_A_start, and use rsi for ptr_B_start (since rsi is free after outer loop setup).
    # We'll compute ptr_B_start in rsi.

    # Recompute: we have rax = i+1. 
    movq    %rax, %rsi
    imulq   %r15, %rsi            # rsi = (i+1)*B_stride
    addq    %r14, %rsi            # rsi = ptr_B_start

    # Vectorized loop over columns (chunks of 4)
    xorq    %rcx, %rcx            # rcx = j_chunk = 0
.Lvec_loop:
    cmpq    %r10, %rcx
    jge     .Lvec_done

    # Load accumulator = B[i, j_chunk:j_chunk+4]
    vmovupd (%r8, %rcx, 8), %ymm1

    # Initialize k-loop pointers
    movq    %r11, %rdx            # ptr_A = ptr_A_start
    movq    %rsi, %rax            # ptr_B = ptr_B_start

    # k_count = m - i - 1
    movq    %rbx, %r9
    subq    %rdi, %r9
    decq    %r9                   # r9 = k_count
    jle     .Lk_loop_done         # skip if no k iterations

.Lk_loop:
    # Load a = A[k, i] (scalar)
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

    decq    %r9
    jne     .Lk_loop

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

    # k-loop for scalar
    movq    %r11, %rdx            # ptr_A = ptr_A_start
    movq    %rsi, %rax            # ptr_B = ptr_B_start

    movq    %rbx, %r9
    subq    %rdi, %r9
    decq    %r9                   # k_count
    jle     .Lscalar_k_done

.Lscalar_k_loop:
    vmovsd  (%rdx), %xmm2         # a
    vmovsd  (%rax, %rcx, 8), %xmm3 # b
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    %rbp, %rdx
    addq    %r15, %rax
    decq    %r9
    jne     .Lscalar_k_loop

.Lscalar_k_done:
    vmulsd  %xmm0, %xmm1, %xmm1   # multiply by alpha
    vmovsd  %xmm1, (%r8, %rcx, 8) # store

    incq    %rcx
    jmp     .Lscalar_loop

.Lscalar_done:
    # Advance to next row/column
    addq    %r15, %r8             # curr_B_row += B_stride
    addq    $8, %r9               # curr_A_col += 8 (since column index increases by 1)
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
