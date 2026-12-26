.globl trmm
.type trmm, @function
trmm:
    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12         # r12 = m
    mov %rsi, %r13         # r13 = n
    mov %rdx, %r14         # r14 = A
    mov %rcx, %r15         # r15 = B
    movsd %xmm0, -16(%rbp) # Save alpha on stack
    
    # Process rows i from 0 to m-1
    xor %rbx, %rbx         # rbx = i = 0
    
.L_i_loop:
    cmp %r12, %rbx
    jge .L_done
    
    # Process columns j from 0 to n-1
    xor %r10, %r10         # r10 = j = 0
    
.L_j_loop:
    cmp %r13, %r10
    jge .L_i_next
    
    # Check if we can process 4 elements with SIMD (j+4 <= n)
    mov %r10, %rax
    add $4, %rax
    cmp %r13, %rax
    jle .L_j_simd
    
    # Scalar path for remainder elements
.L_j_scalar:
    cmp %r13, %r10
    jge .L_i_next
    
    # Compute index for B[i,j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load and scale B[i,j] by alpha
    movsd (%r15, %rax, 8), %xmm1
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    
    # Add alpha * A[k,i] * B[k,j] for k > i
    mov %rbx, %rcx
    inc %rcx                # k = i+1
    
.L_k_scalar:
    cmp %r12, %rcx
    jge .L_k_scalar_end
    
    # Load A[k,i]
    mov %rcx, %r9
    imul %r12, %r9
    add %rbx, %r9
    movsd (%r14, %r9, 8), %xmm3
    
    # Load B[k,j]
    mov %rcx, %r9
    imul %r13, %r9
    add %r10, %r9
    movsd (%r15, %r9, 8), %xmm4
    
    # Accumulate: alpha * A[k,i] * B[k,j]
    movsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    inc %rcx
    jmp .L_k_scalar
    
.L_k_scalar_end:
    # Store result back to B[i,j]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15, %rax, 8)
    
    inc %r10
    jmp .L_j_loop
    
    # SIMD path: process 4 elements simultaneously
.L_j_simd:
    # Load B[i,j:j+3]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    vmovupd (%r15, %rax, 8), %ymm1
    
    # Scale by alpha
    movsd -16(%rbp), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    
    # k loop for SIMD
    mov %rbx, %rcx
    inc %rcx                # k = i+1
    
.L_k_simd:
    cmp %r12, %rcx
    jge .L_k_simd_end
    
    # Load A[k,i]
    mov %rcx, %r9
    imul %r12, %r9
    add %rbx, %r9
    movsd (%r14, %r9, 8), %xmm3
    
    # Load B[k,j:j+3]
    mov %rcx, %r9
    imul %r13, %r9
    add %r10, %r9
    vmovupd (%r15, %r9, 8), %ymm4
    
    # Compute alpha * A[k,i] * B[k,j:j+3]
    vbroadcastsd %xmm3, %ymm3
    movsd -16(%rbp), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm3, %ymm4, %ymm4
    
    vaddpd %ymm4, %ymm1, %ymm1
    
    inc %rcx
    jmp .L_k_simd
    
.L_k_simd_end:
    # Store result back to B[i,j:j+3]
    mov %rbx, %rax
    imul %r13, %rax
    add %r10, %rax
    vmovupd %ymm1, (%r15, %rax, 8)
    
    add $4, %r10
    jmp .L_j_loop
    
.L_i_next:
    inc %rbx
    jmp .L_i_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
