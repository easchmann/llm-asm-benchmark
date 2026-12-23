.globl syrk
.text
syrk:
    # System V ABI: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r9        # r9 = n
    imulq %rdi, %r9       # r9 = n * n
    movq %rdi, %r10
    shlq $3, %r10         # r10 = 8 * n
    movq %rsi, %r13       # r13 = m
    movq %rsi, %r14
    shlq $3, %r14         # r14 = 8 * m
    movq %rdx, %rbx       # rbx = C
    movq %rcx, %r12       # r12 = A

    vbroadcastsd %xmm0, %ymm1 # ymm1 = alpha
    vbroadcastsd %xmm1, %ymm2 # ymm2 = beta

    xorq %rdi, %rdi       # row index scaled by 8n

.row_loop:
    movq %rdi, %rsi
    shrq $3, %rsi
    cmpq %r9, %rsi
    jge .done

    leaq (%rbx, %rdi), %rbp # rbp = &C[i,0]
    
    # Element count: i + 1
    movq %rsi, %r8
    incq %r8              # r8 = i + 1

    # Phase 1: Scale C by beta
    movq %r8, %rax
    movq %rbp, %rsi
    
    # Vectorized scaling
.beta_vec:
    cmpq $4, %rax
    jl .beta_scalar
    
    vmovupd (%rsi), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    
    addq $32, %rsi
    subq $4, %rax
    jmp .beta_vec
    
.beta_scalar:
    testq %rax, %rax
    jz .beta_done
    
    vmovsd (%rsi), %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    
    addq $8, %rsi
    decq %rax
    jmp .beta_scalar

.beta_done:
    # Phase 2: C += alpha * A * A'
    xorq %r15, %r15       # k = 0
    
.k_loop:
    cmpq %r13, %r15
    jge .next_row
    
    # Load scalar A[i,k]
    movq %rdi, %rax
    addq %r12, %rax
    vmovsd (%rax, %r15, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd %ymm1, %ymm3, %ymm3 # ymm3 = coefficient
    
    # Compute offset for A[j,k]
    xorq %rdx, %rdx       # j = 0
                
    # Pointer to A[0,k]
    leaq (%r12, %r15, 8), %rsi 
    
    # Vectorized update loop
    movq %r8, %rax
    movq %rbp, %r11
    
.add_vec:
    cmpq $4, %rax
    jl .add_scalar
    
    # Manually gather 4 doubles of A
    vmovsd (%rsi, %rdx, 1), %xmm4
    vmovsd 8(%rsi, %rdx, 1), %xmm5
    vmovhps 16(%rsi, %rdx, 1), %xmm5, %xmm5
    vunpcklpd %xmm4, %xmm5, %xmm4
    vmovsd 24(%rsi, %rdx, 1), %xmm5
    vmovsd 32(%rsi, %rdx, 1), %xmm6
    vmovhps 40(%rsi, %rdx, 1), %xmm6, %xmm6
    vunpcklpd %xmm5, %xmm6, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd (%r11), %ymm4, %ymm0
    vmovupd %ymm0, (%r11)
    
    addq $32, %r11
    addq $32, %rdx         # Advance j by 4
    subq $4, %rax
    jmp .add_vec

.add_scalar:
    testq %rax, %rax
    jz .k_continue
    
    vmovsd (%rsi, %rdx, 1), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd (%r11), %xmm4, %xmm0
    vmovsd %xmm0, (%r11)
    
    addq $8, %r11
    addq $8, %rdx
    decq %rax
    jmp .add_scalar

.k_continue:
    incq %r15
    jmp .k_loop

.next_row:
    addq %r10, %rdi
    jmp .row_loop
    
.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
