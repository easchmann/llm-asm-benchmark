.globl cholesky
cholesky:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = A
    xorq %r14, %r14          # r14 = j = 0
    
.L_j_loop:
    cmpq %r12, %r14
    jge .L_return_success
    
    # Calculate d = A[j*n + j]
    movq %r14, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # For k from 0 to j-1: d -= A[j*n + k] * A[j*n + k]
    xorq %r15, %r15
    
.L_k_loop_j:
    cmpq %r14, %r15
    jge .L_k_loop_j_done
    
    movq %r14, %rax
    imulq %r12, %rax
    addq %r15, %rax
    movsd (%r13,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    incq %r15
    jmp .L_k_loop_j
    
.L_k_loop_j_done:
    # Check if d > 0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .L_return_failure
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store A[j*n + j] = d
    movq %r14, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    # For i from j+1 to n-1
    leaq 1(%r14), %r15
    
.L_i_loop:
    cmpq %r12, %r15
    jge .L_i_loop_done
    
    # Calculate s = A[i*n + j]
    movq %r15, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movsd (%r13,%rax,8), %xmm1
    
    # For k from 0 to j-1: s -= A[i*n + k] * A[j*n + k]
    xorq %rcx, %rcx
    
.L_k_loop_i:
    cmpq %r14, %rcx
    jge .L_k_loop_i_done
    
    movq %r15, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    movq %r14, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    
    incq %rcx
    jmp .L_k_loop_i
    
.L_k_loop_i_done:
    # A[i*n + j] = s / d
    divsd %xmm0, %xmm1
    
    # Store back to A[i*n + j]
    movq %r15, %rax
    imulq %r12, %rax
    addq %r14, %rax
    movsd %xmm1, (%r13,%rax,8)
    
    incq %r15
    jmp .L_i_loop
    
.L_i_loop_done:
    incq %r14
    jmp .L_j_loop
    
.L_return_success:
    xorq %rax, %rax
    jmp .L_exit
    
.L_return_failure:
    movq %r14, %rax
    addq $1, %rax
    
.L_exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
