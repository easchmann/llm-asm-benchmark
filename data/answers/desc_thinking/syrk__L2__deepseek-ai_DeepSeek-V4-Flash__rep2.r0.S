.section .text
.globl syrk
.type syrk, @function

syrk:
    # Input:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A
    #
    # We'll use:
    # r8  = row index i
    # r9  = column index j
    # r10 = inner loop counter (k)
    # r11 = temporary for address calculations
    # r12 = n (saved)
    # r13 = m (saved)
    # r14 = C base (saved)
    # r15 = A base (saved)
    # xmm2 = running sum of alpha * A[i][k] * A[j][k]
    # xmm3 = alpha * A[i][k]
    # xmm4 = temp multiply
    # xmm5 = beta * C[i][j]
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C
    movq %rcx, %r15          # A
    
    # For each i from 0 to n-1
    xorq %r8, %r8            # i = 0
    
row_loop:
    cmpq %r12, %r8
    jge done
    
    # For each j from 0 to i (lower triangle including diagonal)
    xorq %r9, %r9            # j = 0
    
col_loop:
    cmpq %r8, %r9
    jg next_row              # if j > i, move to next row
    
    # Compute sum = sum_{k=0}^{m-1} alpha * A[i][k] * A[j][k]
    xorpd %xmm2, %xmm2       # sum = 0.0
    xorq %r10, %r10          # k = 0
    
inner_loop:
    cmpq %r13, %r10
    jge end_inner
    
    # Load A[i][k]
    movq %r8, %r11
    imulq %r13, %r11         # i * m
    addq %r10, %r11          # + k
    leaq (%r15,%r11,8), %r11 # address of A[i][k]
    movsd (%r11), %xmm3      # A[i][k]
    
    # Multiply by alpha
    mulsd %xmm0, %xmm3       # alpha * A[i][k]
    
    # Load A[j][k]
    movq %r9, %r11
    imulq %r13, %r11         # j * m
    addq %r10, %r11          # + k
    leaq (%r15,%r11,8), %r11 # address of A[j][k]
    movsd (%r11), %xmm4      # A[j][k]
    
    # Multiply and add to sum
    mulsd %xmm4, %xmm3       # alpha * A[i][k] * A[j][k]
    addsd %xmm3, %xmm2       # sum += ...
    
    incq %r10
    jmp inner_loop
    
end_inner:
    # Load C[i][j]
    movq %r8, %r11
    imulq %r12, %r11         # i * n
    addq %r9, %r11           # + j
    leaq (%r14,%r11,8), %r11 # address of C[i][j]
    movsd (%r11), %xmm5      # C[i][j]
    
    # Multiply by beta
    mulsd %xmm1, %xmm5       # beta * C[i][j]
    
    # Add the sum
    addsd %xmm2, %xmm5       # alpha*AA^T + beta*C
    
    # Store back to C[i][j]
    movsd %xmm5, (%r11)
    
    incq %r9
    jmp col_loop
    
next_row:
    incq %r8
    jmp row_loop
    
done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size syrk, .-syrk
