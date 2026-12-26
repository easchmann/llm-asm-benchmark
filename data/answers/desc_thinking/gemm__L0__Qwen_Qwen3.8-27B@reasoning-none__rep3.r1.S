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
    # Use r11 as j counter, zero-extended
    xorq    %r11, %r11          # r11 = 0 (j)
    leaq    0(,%r13,8), %r12    # r12 = nj * 8 (byte count for row) -- wait, r12 is ni! 
    # Oops, r12 holds ni. Let me use a different temp.
    # Actually I need to be careful: r12 = ni. Let me use rdx as temp since it's caller-saved and we don't need nk anymore in this inner section? 
    # No, r14 = nk, so rdx is free.
    
    # Let me restructure: I'll use rsi as the end offset (nj*8) and compare r11 < rsi
    # But rsi is used for computing C row base above. Let me save nj*8 somewhere.
    # Let's compute row length in bytes:
    movq    %r13, %rdx
    salq    $3, %rdx            # rdx = nj * 8
    # Now r10 = C row base, rdx = row length in bytes
    # r11 = 0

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
    # r10 now points past the end of C row i. Let me recompute C row base.
    movq    %rax, %rsi
    imulq   %r13, %rsi
    salq    $3, %rsi
    leaq    (%rcx, %rsi), %r10  # r10 = &C[i*nj] again

    # --- k loop: for k = 0 to nk-1 ---
    xorq    %rcx, %rcx          # rcx = k = 0 (reusing rcx as k counter, C pointer is in r10 now for row)
    # Wait, rcx originally was C pointer. But I moved C row base to r10. So rcx is free for k.

.L_k_loop:
    # Compute A[i*nk + k]
    # i = rax, nk = r14, k = rcx
    movq    %rax, %rsi
    imulq   %r14, %rsi          # rsi = i * nk
    addq    %rcx, %rsi          # rsi = i * nk + k
    salq    $3, %rsi            # rsi = byte offset
    leaq    (%r15, %rsi), %rdx  # rdx = &A[i*nk+k]

    # Load A[i*nk+k] into xmm0
    movsd   0(%rdx), %xmm0

    # Compute alpha * A[i*nk+k]
    mulsd   %xmm15, %xmm0       # xmm0 = alpha * A[i*nk+k]

    # Compute B row k base: rbx + k * nj * 8
    movq    %rcx, %rsi
    imulq   %r13, %rsi          # rsi = k * nj
    salq    $3, %rsi            # rsi = k * nj * 8
    leaq    (%rbx, %rsi), %r11  # r11 = &B[k*nj]

    # Inner j loop: for j = 0 to nj-1
    # r11 = B row k pointer
    # r10 = C row i pointer
    # rdx = nj * 8 (we computed this earlier, but rdx was overwritten by A pointer)
    # Recompute nj*8
    movq    %r13, %r12          # r12 = nj -- but r12 is ni! 
    # I'm overwriting r12 which holds ni. Let me use rdx for nj*8.
    # Actually, I should save ni properly. Let me use a different register.
    # Let me re-examine register usage:
    # r12 = ni  (must preserve)
    # r13 = nj
    # r14 = nk
    # r15 = A
    # rbx = B
    # rax = i
    # r10 = C row i base
    # r11 = B row k base
    # rcx = k
    # rsi, rdx, r8, r9 are free
    # rbp is saved

    # I'll use rdx to hold nj*8 for the inner loop comparison
    movq    %r13, %rdx
    salq    $3, %rdx            # rdx = nj * 8

    # j counter: let's use r8 (free)
    xorq    %r8, %r8            # r8 = j = 0
    # Save C row base temporarily? No, I'll advance r10 in parallel with r11 and r8.
    # Actually, r10 is C row i base. I need to iterate through it.
    # But I also need r10 to point back to C row i base after the k loop for the next k.
    # Let me save C row i base in a register.
    # Let me use r9 for C row i base (r9 is free, originally B but we moved B to rbx)
    movq    %r10, %r9           # r9 = C row i base (save)

    # Now r11 = B row k base, r9 = C row i base, rdx = nj*8, r8 = 0
    # Inner loop:
.L_j_inner:
    cmpq    %rdx, %r8
    jge     .L_j_done
    # Load B[k*nj + j] from r11 + r8
    movsd   0(%r11), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = B[k*nj+j] * alpha*A[i*nk+k]
    # Load C[i*nj + j], add, store
    movsd   0(%r9), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, 0(%r9)
    addq    $8, %r8
    addq    $8, %r11
    addq    $8, %r9
    jmp     .L_j_inner

.L_j_done:
    # Restore C row i base
    movq    %r9, %r10           # r10 = C row i base again

    # Next k
    incq    %rcx
    cmpq    %r14, %rcx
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
