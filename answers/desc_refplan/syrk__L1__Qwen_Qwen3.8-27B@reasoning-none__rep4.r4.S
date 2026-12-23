    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    # Callee-saved: rbx, r12-r15
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Precompute:
    # rbx = m & -4 (number of 4-double vector chunks)
    # r12 = 8*m (bytes per row in A)
    # r13 = 8*n (bytes per row in C)
    movq    %rsi, %rbx
    andq    $-4, %rbx
    
    movq    %rsi, %r12
    salq    $3, %r12       # r12 = 8*m
    
    movq    %rdi, %r13
    salq    $3, %r13       # r13 = 8*n

    # r14 = pointer to current row of C (starts at C)
    movq    %rdx, %r14
    # r15 = pointer to row i of A (starts at A)
    movq    %rcx, %r15

    # i loop counter
    xorq    %rax, %rax     # rax = i = 0

.Louter:
    cmpq    %rdi, %rax
    jge     .Ldone

    # For each i, reset j=0 and r8=A (row j of A)
    movq    %rcx, %r8      # r8 = A (j=0)
    xorq    %r11, %r11     # r11 = j = 0

.Linner:
    cmpq    %rax, %r11
    jg      .Lend_inner

    # Compute dot product d = sum_k A[i][k] * A[j][k]
    # A[i][*] is at r15, A[j][*] is at r8
    
    vpxor   %ymm2, %ymm2, %ymm2
    
    # Vector part
    movq    %rbx, %rax
    movq    %r15, %r12
    movq    %r8,  %r13

.Ldotvec:
    testq   %rax, %rax
    jle     .Ldotvec_done
    vmovupd (%r12), %ymm3
    vmovupd (%r13), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax
    jmp     .Ldotvec
.Ldotvec_done:

    # Scalar tail
    movq    %rsi, %rax
    andq    $3, %rax

.Ldottail:
    testq   %rax, %rax
    jle     .Ldotreduce
    vmulsd  (%r12), %xmm3, %xmm3
    vmulsd  (%r13), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r12
    addq    $8, %r13
    subq    $1, %rax
    jmp     .Ldottail
.Ldotreduce:

    # Reduce ymm2: sum all 4 lanes
    vmovupd %ymm2, %ymm3
    vextractf128 $1, %ymm3, %xmm3   # high: [d2, d3]
    vextractf128 $0, %ymm2, %xmm4   # low: [d0, d1]
    vaddpd  %xmm4, %xmm3, %xmm3     # [d0+d2, d1+d3]
    vaddsd  %xmm3, %xmm3, %xmm3     # scalar sum in low 64 bits

    # Now xmm3 has the dot product
    # C[i][j] is at r14 + j*8
    movq    %r11, %rax
    salq    $3, %rax
    leaq    (%r14, %rax), %rax      # rax = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd  %xmm0, %xmm3, %xmm3     # xmm3 = alpha * d
    vmulsd  (%rax), %xmm1, %xmm4    # xmm4 = beta * C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4     # xmm4 = result
    movsd   %xmm4, (%rax)

    # Advance j
    addq    $1, %r11
    addq    %r12, %r8                # r8 += 8*m

    jmp     .Linner

.Lend_inner:
    # Advance i
    addq    $1, %rax
    addq    %r13, %r14               # r14 += 8*n (next row of C)
    addq    %r12, %r15               # r15 += 8*m (next row of A)
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
