.globl mm2
mm2:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Load additional arguments from stack
    # After 5 pushes (40 bytes), stack layout is:
    # [rsp+48]: B pointer
    # [rsp+56]: C pointer
    # [rsp+64]: D pointer
    mov 48(%rsp), %r10  # B pointer
    mov 56(%rsp), %r11  # C pointer
    mov 64(%rsp), %r12  # D pointer
    
    # Save argument pointers in callee-saved registers
    mov %r8, %r13       # tmp pointer in r13
    mov %r9, %r8        # A pointer in r8
    
    # Register layout:
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8: A, r10: B, r11: C, r12: D, r13: tmp
    
    # ==================================================
    # Part 1: Compute tmp = alpha * A * B
    # ==================================================
    xor %r14, %r14      # i = 0
.L_p1_i_loop:
    cmp %rdi, %r14
    jge .L_end_part1
    
    xor %r15, %r15      # j = 0
.L_p1_j_loop:
    cmp %rsi, %r15
    jge .L_p1_i_next
    
    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xorpd %xmm2, %xmm2  # sum accumulator = 0
    xor %rbx, %rbx      # k = 0
    
.L_p1_k_loop:
    cmp %rdx, %rbx
    jge .L_p1_j_store
    
    # Load A[i*nk + k]
    mov %r14, %rax
    imul %rdx, %rax     # rax = i * nk
    add %rbx, %rax      # rax = i * nk + k
    shl $3, %rax        # multiply by 8 (double size)
    movsd (%r8, %rax), %xmm3
    
    # Load B[k*nj + j]
    mov %rbx, %rax
    imul %rsi, %rax     # rax = k * nj
    add %r15, %rax      # rax = k * nj + j
    shl $3, %rax
    movsd (%r10, %rax), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %rbx
    jmp .L_p1_k_loop
    
.L_p1_j_store:
    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    mov %r14, %rax
    imul %rsi, %rax     # rax = i * nj
    add %r15, %rax      # rax = i * nj + j
    shl $3, %rax
    movsd %xmm2, (%r13, %rax)
    
    inc %r15
    jmp .L_p1_j_loop
    
.L_p1_i_next:
    inc %r14
    jmp .L_p1_i_loop
    
.L_end_part1:
    
    # ==================================================
    # Part 2: Compute D = beta * D + tmp * C
    # ==================================================
    xor %r14, %r14      # i = 0
.L_p2_i_loop:
    cmp %rdi, %r14
    jge .L_end_part2
    
    xor %r15, %r15      # j = 0
.L_p2_j_loop:
    cmp %rcx, %r15      # compare with nl
    jge .L_p2_i_next
    
    # Load D[i*nl + j]
    mov %r14, %rax
    imul %rcx, %rax     # rax = i * nl
    add %r15, %rax      # rax = i * nl + j
    shl $3, %rax
    movsd (%r12, %rax), %xmm2
    
    # Multiply D[i][j] by beta
    mulsd %xmm1, %xmm2
    
    # Compute sum_k tmp[i][k] * C[k][j]
    xorpd %xmm3, %xmm3  # sum accumulator = 0
    xor %rbx, %rbx      # k = 0
    
.L_p2_k_loop:
    cmp %rsi, %rbx      # compare with nj
    jge .L_p2_j_store
    
    # Load tmp[i*nj + k]
    mov %r14, %rax
    imul %rsi, %rax     # rax = i * nj
    add %rbx, %rax      # rax = i * nj + k
    shl $3, %rax
    movsd (%r13, %rax), %xmm4
    
    # Load C[k*nl + j]
    mov %rbx, %rax
    imul %rcx, %rax     # rax = k * nl
    add %r15, %rax      # rax = k * nl + j
    shl $3, %rax
    movsd (%r11, %rax), %xmm5
    
    # Accumulate: sum += tmp[i][k] * C[k][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %rbx
    jmp .L_p2_k_loop
    
.L_p2_j_store:
    # D[i][j] = beta * D[i][j] + sum
    addsd %xmm3, %xmm2
    
    mov %r14, %rax
    imul %rcx, %rax     # rax = i * nl
    add %r15, %rax      # rax = i * nl + j
    shl $3, %rax
    movsd %xmm2, (%r12, %rax)
    
    inc %r15
    jmp .L_p2_j_loop
    
.L_p2_i_next:
    inc %r14
    jmp .L_p2_i_loop
    
.L_end_part2:
    
    # Restore callee-saved registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
