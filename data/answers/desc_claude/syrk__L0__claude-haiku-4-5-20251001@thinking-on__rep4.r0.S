.globl syrk

syrk:
    # Arguments (System V AMD64 ABI):
    # rdi: n, rsi: m
    # xmm0: alpha, xmm1: beta
    # rdx: C, rcx: A
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save alpha and beta in callee-saved XMM registers
    movsd %xmm0, %xmm8      # alpha
    movsd %xmm1, %xmm9      # beta
    
    # Move arguments to callee-saved registers
    movq %rdi, %r12         # n
    movq %rsi, %r13         # m
    movq %rdx, %r14         # C
    movq %rcx, %r15         # A
    
    xorq %r8, %r8           # i = 0
    
.loop_i:
    cmpq %r12, %r8          # if i >= n, done
    jge .done
    
    # Compute C_row = &C[i*n]
    movq %r8, %rax
    imulq %r12, %rax        # rax = i*n
    leaq (%r14, %rax, 8), %r9
    
    # Compute A_row = &A[i*m]
    movq %r8, %rax
    imulq %r13, %rax        # rax = i*m
    leaq (%r15, %rax, 8), %r10
    
    # Scale C[i*n + 0..i*n+i] by beta
    xorq %r11, %r11         # j = 0
    
.loop_scale:
    cmpq %r8, %r11          # while j <= i
    jg .end_scale
    
    movsd (%r9, %r11, 8), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r9, %r11, 8)
    
    incq %r11
    jmp .loop_scale
    
.end_scale:
    # For each k, add rank-1 update
    xorq %rbx, %rbx         # k = 0
    
.loop_k:
    cmpq %r13, %rbx         # while k < m
    jge .next_i
    
    # Load A[i*m + k] and multiply by alpha
    movsd (%r10, %rbx, 8), %xmm0
    mulsd %xmm8, %xmm0
    
    # For each j in [0, i], add update
    xorq %r11, %r11         # j = 0
    
.loop_j:
    cmpq %r8, %r11          # while j <= i
    jg .next_k
    
    # Load A[j*m + k]
    movq %r11, %rax
    imulq %r13, %rax        # rax = j*m
    addq %rbx, %rax         # rax = j*m + k
    movsd (%r15, %rax, 8), %xmm1
    
    # C[i*n+j] += (alpha*A[i*m+k]) * A[j*m+k]
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    
    movsd (%r9, %r11, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9, %r11, 8)
    
    incq %r11
    jmp .loop_j
    
.next_k:
    incq %rbx
    jmp .loop_k
    
.next_i:
    incq %r8
    jmp .loop_i
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
