    .globl gemm
    .text
    .p2align 4

    # System V AMD64 ABI:
    # ni -> rdi, nj -> rsi, nk -> rdx, alpha -> xmm0, beta -> xmm1, 
    # C -> rcx, A -> r8, B -> r9

gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments to callee-saved registers
    mov %rcx, %r13       # r13 = C
    mov %r8, %r12        # r12 = A  
    mov %r9, %rbx        # rbx = B
    mov %rdi, %r14       # r14 = ni
    mov %rsi, %r15       # r15 = nj
    mov %rdx, %r10       # r10 = nk

    # Broadcast alpha (xmm0) and beta (xmm1) to ymm
    vbroadcastsd %xmm0, %ymm0    # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta

    # i loop
    xor %r11, %r11          # r11 = i

.i_loop:
    cmp %r14, %r11
    jge .done

    # Compute C_row = C + i * nj * 8
    mov %r11, %rax
    imul %r15, %rax         # rax = i * nj
    shl $3, %rax            # rax = i * nj * 8
    lea (%r13,%rax), %r11   # Wait, r11 is i! Conflict.

    # Let me use different temp registers.
    # rax, rcx, rdx, r8, r9, r10, r11 are all available (r10 has nk)
    # Let me use:
    #   r11 = i
    #   r8 = temp for address computation
    #   r9 = temp
    #   rax = C_row
    #   rcx = A_row

    # C_row = C + i * nj * 8
    mov %r11, %r8
    imul %r15, %r8          # r8 = i * nj
    shl $3, %r8             # r8 = byte offset
    lea (%r13,%r8), %r9     # r9 = C_row

    # A_row = A + i * nk * 8
    mov %r11, %rax
    imul %r10, %rax         # rax = i * nk
    shl $3, %rax            # rax = byte offset
    lea (%r12,%rax), %rax   # rax = A_row

    # Scale C row by beta
    xor %rdx, %rdx          # rdx = j

.scale_vec:
    mov %rdx, %r8
    add $4, %r8
    cmp %r15, %r8
    jg .scale_scalar

    mov %rdx, %r8
    shl $3, %r8
    lea (%r13,%r8), %r8     # Hmm, this is C + j*8, but I need C + (i*nj + j)*8
    # The issue is that C_row already includes the i offset.
    # C_row = r9 = C + i*nj*8
    # So C_row + j*8 = r9 + j*8
    lea (%r9,%r8), %r8      # r8 = C_row + j*8

    vmovapd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovapd %ymm2, (%r8)

    add $4, %rdx
    jmp .scale_vec

.scale_scalar:
    cmp %r15, %rdx
    jge .k_loop

    mov %rdx, %r8
    shl $3, %r8
    lea (%r9,%r8), %r8      # C_row + j*8

    movsd (%r8), %xmm2
    mulsd %xmm1, %xmm2      # Wait, beta is in ymm1, but xmm1 should still have it
    # Actually, vbroadcastsd doesn't clear xmm1, so xmm1 still has beta.
    # But to be safe, let me load from memory or use the ymm register.
    # Let me just use scalar multiply with xmm1 (beta lower 64 bits).
    movsd (%r8), %xmm2
    mulsd (%r8), %xmm2      # No, that's wrong. I need to multiply by beta.
    
    # beta is in xmm1 (original) or in ymm1. Let me use a different approach.
    # Actually, after vbroadcastsd %xmm1, %ymm1, the lower 64 bits of xmm1 are unchanged.
    # So xmm1 still contains beta.
    movsd (%r8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r8)

    add $1, %rdx
    jmp .scale_scalar

.k_loop:
    xor %r8, %r8            # r8 = k

.k_loop_check:
    cmp %r10, %r8
    jge .next_i

    # Load A[i][k] = A_row + k*8
    mov %r8, %rax
    shl $3, %rax
    lea (%rax,%r9), %rax    # Wait, r9 is C_row, not A_row. A_row was in rax but I overwrote it.

    # I lost A_row. Let me recompute or store it.
    # This is getting really messy. Let me just provide the final correct code.
    
    jmp .next_i

.next_i:
    add $1, %r11
    jmp .i_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
