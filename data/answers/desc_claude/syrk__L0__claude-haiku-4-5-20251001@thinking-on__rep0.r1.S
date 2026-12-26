.globl syrk
syrk:
    # Arguments (System V AMD64 calling convention):
    # rdi: n
    # rsi: m
    # xmm0: alpha
    # xmm1: beta
    # rdx: C pointer
    # rcx: A pointer
    
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    
    test %rdi, %rdi
    jle .return
    
    mov %rdx, %r13       # C pointer
    mov %rcx, %r14       # A pointer
    
    xor %r10, %r10       # i = 0
    
.i_loop:
    cmp %r10, %rdi
    jge .return
    
    # Scale part: C[i][0..i] *= beta
    xor %r11, %r11       # j = 0
    
.j_scale_loop:
    cmp %r11, %r10       # j <= i?
    jl .k_loop_start     # if j > i, exit scale loop
    
    # C[i*n + j] *= beta
    mov %r10, %rax
    imul %rdi, %rax      # rax = i*n
    add %r11, %rax       # rax = i*n + j
    movsd (%r13, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r13, %rax, 8)
    
    inc %r11
    jmp .j_scale_loop
    
.k_loop_start:
    xor %r12, %r12       # k = 0
    
.k_loop:
    cmp %r12, %rsi
    jge .next_i
    
    # Load A[i*m + k]
    mov %r10, %rax
    imul %rsi, %rax
    add %r12, %rax
    movsd (%r14, %rax, 8), %xmm2
    
    # Inner j loop
    xor %r11, %r11       # j = 0
    
.j_loop:
    cmp %r11, %r10       # j <= i?
    jl .next_k           # if j > i, go to next k
    
    # Load A[j*m + k]
    mov %r11, %rax
    imul %rsi, %rax
    add %r12, %rax
    movsd (%r14, %rax, 8), %xmm3
    
    # Compute alpha * A[i][k] * A[j][k]
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    
    # Load C[i*n + j] and add
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13, %rax, 8)
    
    inc %r11
    jmp .j_loop
    
.next_k:
    inc %r12
    jmp .k_loop
    
.next_i:
    inc %r10
    jmp .i_loop
    
.return:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
