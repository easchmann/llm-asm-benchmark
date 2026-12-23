.globl mm2
mm2:
    # Arguments (System V AMD64 ABI):
    # rdi: ni
    # rsi: nj
    # rdx: nk
    # rcx: nl
    # xmm0: alpha
    # xmm1: beta
    # r8: tmp
    # r9: A
    # [rsp + 8]: B (before any pushes)
    # [rsp + 16]: C
    # [rsp + 24]: D
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # After 5 pushes (40 bytes), stack offsets are:
    # [rsp + 48]: B
    # [rsp + 56]: C
    # [rsp + 64]: D
    
    mov 48(%rsp), %r10      # B pointer
    mov 56(%rsp), %r11      # C pointer
    mov 64(%rsp), %r12      # D pointer
    
    # Phase 1: Compute tmp = alpha * (A * B)
    xor %r13, %r13          # i = 0
loop_i_1:
    cmp %rdi, %r13
    jge phase2
    
    xor %r14, %r14          # j = 0
loop_j_1:
    cmp %rsi, %r14
    jge loop_i_1_next
    
    xorpd %xmm2, %xmm2      # sum accumulator = 0
    xor %r15, %r15          # k = 0
loop_k_1:
    cmp %rdx, %r15
    jge loop_k_1_done
    
    # Calculate A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax         # i * nk
    add %r15, %rax          # i*nk + k
    
    # Calculate B[k*nj + j]
    mov %r15, %rbx
    imul %rsi, %rbx         # k * nj
    add %r14, %rbx          # k*nj + j
    
    # sum += A[i*nk + k] * B[k*nj + j]
    movsd (%r9, %rax, 8), %xmm3
    mulsd (%r10, %rbx, 8), %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_1
    
loop_k_1_done:
    # tmp[i*nj + j] = alpha * sum
    mulsd %xmm0, %xmm2
    mov %r13, %rax
    imul %rsi, %rax         # i * nj
    add %r14, %rax          # i*nj + j
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp loop_j_1
    
loop_i_1_next:
    inc %r13
    jmp loop_i_1
    
phase2:
    # Phase 2: Compute D = beta*D + tmp*C
    xor %r13, %r13          # i = 0
loop_i_2:
    cmp %rdi, %r13
    jge done
    
    xor %r14, %r14          # l = 0
loop_l_2:
    cmp %rcx, %r14
    jge loop_i_2_next
    
    xorpd %xmm2, %xmm2      # sum accumulator = 0
    xor %r15, %r15          # j = 0
loop_j_2:
    cmp %rsi, %r15
    jge loop_j_2_done
    
    # Calculate tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax         # i * nj
    add %r15, %rax          # i*nj + j
    
    # Calculate C[j*nl + l]
    mov %r15, %rbx
    imul %rcx, %rbx         # j * nl
    add %r14, %rbx          # j*nl + l
    
    # sum += tmp[i*nj + j] * C[j*nl + l]
    movsd (%r8, %rax, 8), %xmm3
    mulsd (%r11, %rbx, 8), %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_j_2
    
loop_j_2_done:
    # Calculate D[i*nl + l]
    mov %r13, %rax
    imul %rcx, %rax         # i * nl
    add %r14, %rax          # i*nl + l
    
    # D[i*nl + l] = beta * D[i*nl + l] + sum
    movsd (%r12, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r12, %rax, 8)
    
    inc %r14
    jmp loop_l_2
    
loop_i_2_next:
    inc %r13
    jmp loop_i_2
    
done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
