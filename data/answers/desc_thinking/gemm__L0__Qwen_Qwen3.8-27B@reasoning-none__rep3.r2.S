# x86-64 assembly for gemm
# System V calling convention:
#   rdi = ni (long)
#   rsi = nj (long)
#   rdx = nk (long)
#   xmm0 = alpha (double)
#   xmm1 = beta (double)
#   rcx = C (double*)
#   r8  = A (const double*)
#   r9  = B (const double*)

.text
.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers we will modify
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Move arguments to callee-saved / dedicated registers
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = A pointer
    # rbx = B pointer
    # rcx = C pointer (already in rcx, keep it)
    # xmm0 = alpha (caller-saved, but we'll copy to xmm15)
    # xmm1 = beta  (caller-saved, but we'll copy to xmm14)

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %r8, %r15           # r15 = A
    movq    %r9, %rbx           # rbx  = B
    # rcx still holds C

    movapd  %xmm0, %xmm15       # xmm15 = alpha
    movapd  %xmm1, %xmm14       # xmm14 = beta

    # i loop counter
    xorq    %rax, %rax          # rax = i = 0

.L_i_loop:
    # Compute base pointer to C[i*nj]
    # i = rax, nj = r13
    movq    %rax, %rsi
    imulq   %r13, %rsi          # rsi = i * nj
    salq    $3, %rsi            # rsi = i * nj * 8 (byte offset)
    leaq    (%rcx, %rsi), %r10  # r10 = &C[i*nj]

    # --- Multiply C[i*nj..i*nj+nj-1] by beta ---
    # Use r11 as j counter
    xorq    %r11, %r11          # r11 = 0 (j)
    movq    %r13, %rdx
    salq    $3, %rdx            # rdx = nj * 8

.L_beta_inner:
    cmpq    %rdx, %r11
    jge     .L_beta_done
    movsd   0(%r10), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, 0(%r10)
    addq    $8, %r11
    addq    $8, %r10
    jmp     .L_beta_inner

.L_beta_done:
    # r10 now points past the end of C row i. Recompute C row base.
    movq    %rax, %rsi
    imulq   %r13, %rsi
    salq    $3, %rsi
    leaq    (%rcx, %rsi), %r10  # r10 = &C[i*nj] again

    # --- k loop: for k = 0 to nk-1 ---
    xorq    %r8, %r8            # r8 = k = 0 (using r8 as k counter, C pointer is in rcx, row base in r10)

.L_k_loop:
    # Compute A[i*nk + k]
    # i = rax, nk = r14, k = r8
    movq    %rax, %rsi
    imulq   %r14, %rsi          # rsi = i * nk
    addq    %r8, %rsi           # rsi = i * nk + k
    salq    $3, %rsi            # rsi = byte offset
    leaq    (%r15, %rsi), %r9   # r9 = &A[i*nk+k]

    # Load A[i*nk+k] into xmm0
    movsd   0(%r9), %xmm0

    # Compute alpha * A[i*nk+k]
    mulsd   %xmm15, %xmm0       # xmm0 = alpha * A[i*nk+k]

    # Compute B row k base: rbx + k * nj * 8
    movq    %r8, %rsi
    imulq   %r13, %rsi          # rsi = k * nj
    salq    $3, %rsi            # rsi = k * nj * 8
    leaq    (%rbx, %rsi), %r11  # r11 = &B[k*nj]

    # Inner j loop: for j = 0 to nj-1
    # r11 = B row k pointer
    # r10 = C row i pointer
    # rdx = nj * 8
    movq    %r13, %rdx
    salq    $3, %rdx            # rdx = nj * 8

    # j counter: let's use r14 temporarily? No, r14 is nk. Use a temp.
    # Let me use %r11 and %r10 for pointers, and %rax? No, rax is i.
    # I'll use %r15? No, r15 is A.
    # Let me use %rdx for the byte offset counter, and compare with nj*8.
    # Actually, I need a j counter. Let me use %r11 as offset in bytes, starting at 0.
    xorq    %r11, %r11          # r11 = 0 (byte offset for j)
    # But r11 was used for B row base. I need B row base separately.
    # Let me save B row base in %r15? No, r15 is A.
    # Let me use %r14? No, r14 is nk.
    # I need to reorganize registers. Let me use %r11 for B row base and %rax? No.
    
    # Let me use %r12? No, r12 is ni.
    # I'll use %r15? It's A. 
    # Let me save the B row base in a stack variable? That's slow.
    # Alternatively, I can recompute the B row base each time if needed, but that's inefficient.
    
    # Let me re-think register allocation:
    # We have these callee-saved regs: rbx, r12, r13, r14, r15, r10, r11
    # And caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9
    
    # In the k loop:
    # rax = i
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = A
    # rbx = B
    # rcx = C
    # r10 = C row i base
    # r8 = k
    # xmm0 = alpha * A[i*nk+k]
    
    # For the j loop, I need:
    # - B row k base: can compute as rbx + k*nj*8
    # - C row i base: r10
    # - j counter: let's use rsi (caller-saved, free)
    # - nj*8: compute once per k iteration
    
    movq    %r8, %rsi
    imulq   %r13, %rsi
    salq    $3, %rsi
    leaq    (%rbx, %rsi), %r11  # r11 = B row k base

    movq    %r13, %rdx
    salq    $3, %rdx            # rdx = nj * 8

    xorq    %rsi, %rsi          # rsi = 0 (byte offset for j)

.L_j_inner:
    cmpq    %rdx, %rsi
    jge     .L_j_done
    # Load B[k*nj + j] from r11 + rsi
    movsd   0(%r11, %rsi), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = B[k*nj+j] * alpha*A[i*nk+k]
    # Load C[i*nj + j], add, store
    movsd   0(%r10, %rsi), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 0(%r10, %rsi)
    addq    $8, %rsi
    jmp     .L_j_inner

.L_j_done:
    # Next k
    incq    %r8
    cmpq    %r14, %r8
    jl      .L_k_loop

    # Next i
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_i_loop

    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
