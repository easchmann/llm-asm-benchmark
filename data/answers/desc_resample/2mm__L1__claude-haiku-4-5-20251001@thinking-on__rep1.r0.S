.globl mm2
mm2:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $24, %rsp
    
    # Save alpha and beta on stack (passed in xmm0, xmm1)
    movsd %xmm0, 0(%rsp)   # alpha at rsp+0
    movsd %xmm1, 8(%rsp)   # beta at rsp+8
    
    # Load pointers from stack
    # After 5 pushes (40 bytes) and 24 bytes allocation
    mov 72(%rsp), %r8      # tmp
    mov 80(%rsp), %r9      # A
    mov 88(%rsp), %r10     # B
    mov 96(%rsp), %r11     # C
    mov 104(%rsp), %r12    # D
    
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    
    # ========== FIRST PART: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j]) ==========
    xor %r13, %r13         # i = 0
    
loop_i_first:
    cmp %r13, %rdi
    jge first_part_done
    
    xor %r14, %r14         # j = 0
    
loop_j_first:
    cmp %r14, %rsi
    jge next_i_first
    
    xorpd %xmm2, %xmm2     # sum = 0.0
    xor %r15, %r15         # k = 0
    
loop_k_first:
    cmp %r15, %rdx
    jge end_k_first
    
    # Load A[i][k] from A + (i*nk + k)*8
    mov %r13, %rax
    imul %rdx, %rax        # i*nk
    add %r15, %rax         # i*nk + k
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k][j] from B + (k*nj + j)*8
    mov %r15, %rax
    imul %rsi, %rax        # k*nj
    add %r14, %rax         # k*nj + j
    movsd (%r10,%rax,8), %xmm4
    
    # sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_first
    
end_k_first:
    # tmp[i][j] = alpha * sum
    movsd 0(%rsp), %xmm0
    mulsd %xmm0, %xmm2
    
    # Store to tmp[i][j] at tmp + (i*nj + j)*8
    mov %r13, %rax
    imul %rsi, %rax        # i*nj
    add %r14, %rax         # i*nj + j
    movsd %xmm2, (%r8,%rax,8)
    
    inc %r14
    jmp loop_j_first
    
next_i_first:
    inc %r13
    jmp loop_i_first
    
first_part_done:
    # ========== SECOND PART: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j]) ==========
    xor %r13, %r13         # i = 0
    
loop_i_second:
    cmp %r13, %rdi
    jge done
    
    xor %r14, %r14         # j = 0
    
loop_j_second:
    cmp %r14, %rcx
    jge next_i_second
    
    # Compute offset for D[i][j]
    mov %r13, %rax
    imul %rcx, %rax        # i*nl
    add %r14, %rax         # i*nl + j
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    xorpd %xmm2, %xmm2     # sum = 0.0
    xor %r15, %r15         # k = 0
    
loop_k_second:
    cmp %r15, %rsi
    jge end_k_second
    
    # Load tmp[i][k] from tmp + (i*nj + k)*8
    mov %r13, %rbx
    imul %rsi, %rbx        # i*nj
    add %r15, %rbx         # i*nj + k
    movsd (%r8,%rbx,8), %xmm3
    
    # Load C[k][j] from C + (k*nl + j)*8
    mov %r15, %rbx
    imul %rcx, %rbx        # k*nl
    add %r14, %rbx         # k*nl + j
    movsd (%r11,%rbx,8), %xmm4
    
    # sum += tmp[i][k] * C[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_second
    
end_k_second:
    # D[i][j] = beta * D[i][j] + sum
    movsd (%r12,%rax,8), %xmm3
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12,%rax,8)
    
    inc %r14
    jmp loop_j_second
    
next_i_second:
    inc %r13
    jmp loop_i_second
    
done:
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
