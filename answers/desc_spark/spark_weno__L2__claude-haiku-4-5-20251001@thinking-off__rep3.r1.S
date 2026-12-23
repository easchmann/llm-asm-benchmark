.globl spark_weno

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: %rdi=n, %rsi=q, %rdx=flat, %xmm0=smalldens, %xmm1=smallpres, %rcx=qm, %r8=qp
    movq %rdi, %r12          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # flat
    movq %rcx, %r15          # qm
    movq %r8, %rbx           # qp
    movsd %xmm0, 480(%rsp)   # smalldens
    movsd %xmm1, 488(%rsp)   # smallpres
    
    xorq %r10, %r10          # cell loop counter
    
.LC0: 
    cmpq %r12, %r10
    jge .LC1
    
    xorq %r11, %r11          # variable loop
    
.LV0: 
    cmpq $7, %r11
    jge .LC2
    
    # Load q values: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
    # Index calculation: for cell j, index is 7*(j+2)+v where v is the variable
    
    movq %r10, %rax
    subq $2, %rax
    addq $2, %rax            # cell index i-2 adjusted to absolute: (i-2)+2 = i
    # Actually: absolute index = cell_num + 2, so for i-2: (i-2)+2 = i
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm0  # q_{i-2}
    
    movq %r10, %rax
    subq $1, %rax
    addq $2, %rax            # (i-1)+2 = i+1
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm1  # q_{i-1}
    
    movq %r10, %rax
    addq $2, %rax            # i+2
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm2  # q_i
    
    movq %r10, %rax
    addq $3, %rax            # (i+1)+2 = i+3
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm3  # q_{i+1}
    
    movq %r10, %rax
    addq $4, %rax            # (i+2)+2 = i+4
    imulq $7, %rax
    addq %r11, %rax
    movsd (%r13,%rax,8), %xmm4  # q_{i+2}
    
    # Compute candidates for right face
    # P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i
    movsd $0.33333333333333333, %xmm5
    mulsd %xmm0, %xmm5       # (1/3) q_{i-2}
    movsd $-1.16666666666667, %xmm6
    mulsd %xmm1, %xmm6       # -(7/6) q_{i-1}
    addsd %xmm6, %xmm5
    movsd $1.83333333333333, %xmm6
    mulsd %xmm2, %xmm6       # (11/6) q_i
    addsd %xmm6, %xmm5       # P1 in xmm5
    
    # P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1}
    movsd $-0.16666666666667, %xmm6
    mulsd %xmm1, %xmm6       # -(1/6) q_{i-1}
    movsd $0.83333333333333, %xmm7
    mulsd %xmm2, %xmm7       # (5/6) q_i
    addsd %xmm7, %xmm6
    movsd $0.33333333333333333, %xmm7
    mulsd %xmm3, %xmm7       # (1/3) q_{i+1}
    addsd %xmm7, %xmm6       # P2 in xmm6
    
    # P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2}
    movsd $0.33333333333333333, %xmm7
    mulsd %xmm2, %xmm7       # (1/3) q_i
    movsd $0.83333333333333, %xmm8
    mulsd %xmm3, %xmm8       # (5/6) q_{i+1}
    addsd %xmm8, %xmm7
    movsd $-0.16666666666667, %xmm8
    mulsd %xmm4, %xmm8       # -(1/6) q_{i+2}
    addsd %xmm8, %xmm7       # P3 in xmm7
    
    # Compute smoothness indicators
    # beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8       # q_{i-2} - 2*q_{i-1}
    addsd %xmm2, %xmm8       # + q_i
    mulsd %xmm8, %xmm8       # square it
    movsd $1.08333333333333, %xmm9
    mulsd %xmm8, %xmm9       # 13/12 * ...
    
    movsd %xmm0, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8
    subsd %xmm1, %xmm8       # q_{i-2} - 4*q_{i-1}
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8       # + 3*q_i
    mulsd %xmm8, %xmm8       # square it
    movsd $0.25, %xmm10
    mulsd %xmm8, %xmm10      # 1/4 * ...
    addsd %xmm10, %xmm9      # beta1 in xmm9
    
    # beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2
    movsd %xmm1, %xmm8
    subsd %xmm2, %xmm8
    subsd %xmm2, %xmm8       # q_{i-1} - 2*q_i
    addsd %xmm3, %xmm8       # + q_{i+1}
    mulsd %xmm8, %xmm8
    movsd $1.08333333333333, %xmm10
    mulsd %xmm8, %xmm10
    
    movsd %xmm1, %xmm8
    subsd %xmm3, %xmm8       # q_{i-1} - q_{i+1}
    mulsd %xmm8, %xmm8
    movsd $0.25, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10     # beta2 in xmm10
    
    # beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2
    movsd %xmm2, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8       # q_i - 2*q_{i+1}
    addsd %xmm4, %xmm8       # + q_{i+2}
    mulsd %xmm8, %xmm8
    movsd $1.08333333333333, %xmm11
    mulsd %xmm8, %xmm11
    
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8       # 3*q_i
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8
    subsd %xmm3, %xmm8       # - 4*q_{i+1}
    addsd %xmm4, %xmm8       # + q_{i+2}
    mulsd %xmm8, %xmm8
    movsd $0.25, %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm12, %xmm11     # beta3 in xmm11
    
    # tau5 = |beta1 - beta3|
    movsd %xmm9, %xmm8
    subsd %xmm11, %xmm8
    abssd %xmm8, %xmm8       # tau5 in xmm8 (need to handle absolute value)
    
    # For now, store intermediate values and continue
    movsd %xmm5, 0(%rsp)     # P1
    movsd %xmm6, 8(%rsp)     # P2
    movsd %xmm7, 16(%rsp)    # P3
    movsd %xmm9, 24(%rsp)    # beta1
    movsd %xmm10, 32(%rsp)   # beta2
    movsd %xmm11, 40(%rsp)   # beta3
    
    addq $1, %r11
    jmp .LV0
    
.LC2: 
    addq $1, %r10
    jmp .LC0
    
.LC1: 
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $512, %rsp
    popq %rbp
    ret
