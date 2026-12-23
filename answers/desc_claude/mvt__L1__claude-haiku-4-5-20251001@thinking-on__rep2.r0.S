.globl mvt
mvt:
    movq %rdi, %r10        # r10 = n
    testq %r10, %r10
    jz done
    
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xorq %r11, %r11        # r11 = i
    
loop1_i:
    cmpq %r10, %r11
    jge loop1_done
    
    xorpd %xmm0, %xmm0     # sum = 0.0
    xorq %r12, %r12        # r12 = j
    
    movq %r11, %rax
    imulq %r10, %rax
    shlq $3, %rax          # rax = i*n*8
    leaq (%r9, %rax), %r13 # r13 = A + i*n*8
    
loop1_j:
    cmpq %r10, %r12
    jge loop1_j_done
    
    movsd (%r13, %r12, 8), %xmm1
    movsd (%rcx, %r12, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r12
    jmp loop1_j
    
loop1_j_done:
    movsd (%rsi, %r11, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r11, 8)
    
    incq %r11
    jmp loop1_i
    
loop1_done:
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    # Rewritten as: for each j: x2[i:n] += A[j*n:j*n+n] * y_2[j]
    xorq %r12, %r12        # r12 = j
    
loop2_j:
    cmpq %r10, %r12
    jge loop2_done
    
    movsd (%r8, %r12, 8), %xmm3
    vbroadcastsd %xmm3, %ymm0
    
    xorq %r11, %r11        # r11 = i
    
    movq %r12, %rax
    imulq %r10, %rax
    shlq $3, %rax          # rax = j*n*8
    leaq (%r9, %rax), %r13 # r13 = A + j*n*8
    
    movq %r10, %rbx
    andq $-4, %rbx         # rbx = n & ~3 (rounded down to multiple of 4)
    
loop2_i_vec:
    cmpq %rbx, %r11
    jge loop2_i_rem
    
    vmovupd (%r13, %r11, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rdx, %r11, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx, %r11, 8)
    
    addq $4, %r11
    jmp loop2_i_vec
    
loop2_i_rem:
    cmpq %r10, %r11
    jge loop2_j_next
    
    movsd (%r13, %r11, 8), %xmm1
    mulsd %xmm3, %xmm1
    movsd (%rdx, %r11, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx, %r11, 8)
    
    incq %r11
    jmp loop2_i_rem
    
loop2_j_next:
    incq %r12
    jmp loop2_j
    
loop2_done:
    popq %r13
    popq %r12
    popq %rbx
    ret
    
done:
    ret
