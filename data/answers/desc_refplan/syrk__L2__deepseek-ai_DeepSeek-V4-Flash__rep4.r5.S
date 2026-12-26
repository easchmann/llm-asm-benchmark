    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta
    
    # Save working registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A
    
    # rbx = m & -4 (number of 4-element vector iterations)
    movq    %r13, %rbx
    andq    $-4, %rbx
    
    # Main row loop for i = 0 to n-1
    xorl    %r10d, %r10d        # i = 0
    
.L_row_loop:
    cmpq    %r12, %r10
    jge     .L_done
    
    # Compute A row i pointer: A + i*m*8
    movq    %r15, %r8           # r8 = A[i] pointer
    movq    %r10, %rax
    imulq   %r13, %rax          # i * m
    shlq    $3, %rax            # * 8 bytes
    addq    %rax, %r8
    
    # Column loop for j = 0 to i
    xorl    %r11d, %r11d        # j = 0
    movq    %r15, %r9           # r9 = A[0] pointer (for j=0)
    
.L_col_loop:
    cmpq    %r10, %r11
    jg      .L_next_row
    
    # Dot product: sum_{k} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax          # k = 0
    
    # Vector part: k < rbx, step 4
    testq   %rbx, %rbx
    jz      .L_scalar_dot
    
.L_vec_loop:
    cmpq    %rbx, %rax
    jge     .L_reduce
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r9,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .L_vec_loop
    
.L_reduce:
    # Reduce ymm2 to scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    
.L_scalar_dot:
    # Scalar remainder
    cmpq    %r13, %rax
    jge     .L_tail_done
.L_scalar_loop:
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r9,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_scalar_loop
    
.L_tail_done:
    # xmm2[0] = dot product
    
    # Compute C[i][j] address
    movq    %r10, %rax          # i
    imulq   %r12, %rax          # i * n
    addq    %r11, %rax          # + j
    shlq    $3, %rax            # * 8 bytes
    addq    %r14, %rax          # + C base
    
    # Compute C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%rax), %xmm3       # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3 # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2 # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3 # beta*C + alpha*dot
    vmovsd  %xmm3, (%rax)       # store result
    
    # Advance j pointer by m*8
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %r9           # r9 += m*8 (next row of A)
    
    incq    %r11                # j++
    jmp     .L_col_loop
    
.L_next_row:
    incq    %r10                # i++
    jmp     .L_row_loop
    
.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size syrk, .-syrk
