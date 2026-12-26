    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Preserve arguments in callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A
    
    # ymm0 = alpha, ymm1 = beta
    vmovapd %xmm0, %xmm0     # keep alpha in xmm0
    vmovapd %xmm1, %xmm1     # keep beta in xmm1
    
    # Compute m & -4 for the vector part
    movq %r13, %rbx
    andq $-4, %rbx           # rbx = largest multiple of 4 <= m
    
    # Outer loop over rows i
    xorq %r8, %r8            # i = 0
    movq %r14, %r9           # C_row = C
    movq %r15, %r10          # A_row_i = A
    
.Lrow_loop:
    cmpq %r12, %r8
    jge .Ldone
    
    # Inner loop over columns j <= i
    xorq %r11, %r11          # j = 0
    movq %r15, %r11          # A_row_j = A (reset for each i)
    # We'll use r11 both as j counter and as A_row_j pointer
    # Need separate: use r11 for j, keep A_row_j in rbp
    xorq %r11, %r11          # j = 0
    movq %r15, %rbp          # A_row_j = A (will advance per j)
    
.Lcol_loop:
    cmpq %r8, %r11
    jg .Lnext_row            # if j > i, done with this row
    
    # Compute the dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0
    xorq %rax, %rax              # k = 0
    cmpq $0, %rbx
    je .Lscalar_tail
    
    # Vector part: k from 0 to rbx-1 step 4
.Lvector_loop:
    cmpq %rbx, %rax
    jge .Lscalar_tail
    
    # Load A[i][k..k+3]
    vmovupd (%r10,%rax,8), %ymm3
    # Multiply by A[j][k..k+3]
    vmulpd (%rbp,%rax,8), %ymm3, %ymm3
    # Accumulate
    vaddpd %ymm3, %ymm2, %ymm2
    
    addq $4, %rax
    jmp .Lvector_loop
    
.Lscalar_tail:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Now xmm2[0] has the vector partial sum
    
    # Scalar tail: k from rbx to m-1
.Lscalar_loop:
    cmpq %r13, %rax
    jge .Ldot_done
    
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd (%rbp,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    incq %rax
    jmp .Lscalar_loop
    
.Ldot_done:
    # Now xmm2[0] = d (the dot product)
    
    # Compute C[i][j] = beta * C[i][j] + alpha * d
    # Load C[i][j]
    vmovsd (%r9,%r11,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3    # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * d
    vaddsd %xmm3, %xmm2, %xmm2    # sum
    vmovsd %xmm2, (%r9,%r11,8)    # store
    
    # Advance to next j
    incq %r11
    addq %r13, %rbp               # A_row_j += m (since row-major)
    jmp .Lcol_loop
    
.Lnext_row:
    # Advance to next i
    incq %r8
    addq %r12, %r9                # C_row += n
    addq %r13, %r10               # A_row_i += m
    jmp .Lrow_loop
    
.Ldone:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size syrk, .-syrk
