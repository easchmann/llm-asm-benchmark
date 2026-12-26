    .text
    .globl spark_cfldt
    .p2align 4

spark_cfldt:
    # System V ABI x86-64:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = dx
    # xmm1 = cfl

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save dx and cfl to stack
    # We'll use 8(%rsp) for cfl, 16(%rsp) for dx
    movsd %xmm1, 8(%rsp)
    movsd %xmm0, 16(%rsp)

    # r13 = 1/dx
    # Load dx
    movsd 16(%rsp), %xmm2
    # Load 1.0
    movsd L1_0(%rip), %xmm3
    divsd %xmm2, %xmm3   # xmm3 = 1.0/dx
    movsd %xmm3, 24(%rsp)  # save lambda = 1/dx

    # r12 will hold R* (max R so far), initialized to 0
    # n is in rdi, q is in rsi
    # We need to iterate through cells.
    
    # For efficiency, we'll process cells one at a time (or in batches).
    # Each cell is 7 doubles = 56 bytes.
    
    # Initialize R* = 0
    xorps %xmm4, %xmm4   # xmm4 = 0.0 (R*)
    
    # Save R* to memory for comparison later
    # We'll use a scalar approach for clarity and correctness.
    
    # Loop:
    #   i = 0; i < n; i++
    #   rho = q[7*i + 0]
    #   u   = q[7*i + 1]
    #   p   = q[7*i + 4]
    #   gamma = q[7*i + 5]
    #   a2 = gamma * p / rho
    #   s = fabs(u) + sqrt(a2)
    #   R_i = s * lambda
    #   if R_i > R*: R* = R_i
    
    # Let's use r12 as the loop counter, r13 as... wait, I used r13 for lambda.
    # Let me use:
    #   r12 = loop counter
    #   r13 = lambda (already saved in memory)
    #   We'll keep R* in xmm4 and compare
    
    xorl %r12d, %r12d    # r12 = 0 (loop counter)
    
    # Save n to r13? No, let's use r14 for n
    movq %rdi, %r14       # r14 = n
    
    .Lloop:
    cmpq %r14, %r12
    jge .Ldone
    
    # Current cell index is r12
    # Base address of cell r12: rsi + 7*r12*8 = rsi + 56*r12
    # Compute address: rsi + 56*r12
    movq %r12, %rax
    imulq $56, %rax, %rax  # rax = 56 * r12
    addq %rsi, %rax         # rax = q + 56*r12
    
    # Load values
    # rho = *(q + 56*r12 + 0)
    movsd 0(%rax), %xmm0     # rho
    # u = *(q + 56*r12 + 8)
    movsd 8(%rax), %xmm1     # u
    # p = *(q + 56*r12 + 32)
    movsd 32(%rax), %xmm2    # p
    # gamma = *(q + 56*r12 + 40)
    movsd 40(%rax), %xmm3    # gamma
    
    # a2 = gamma * p / rho
    mulsd %xmm2, %xmm3       # xmm3 = gamma * p
    divsd %xmm0, %xmm3       # xmm3 = gamma * p / rho = a2
    
    # sqrt(a2)
    sqrtsd %xmm3, %xmm3      # xmm3 = sqrt(a2)
    
    # fabs(u)
    movsd %xmm1, %xmm5       # xmm5 = u
    andpd .LCmask_sign, %xmm5  # Clear sign bit to get fabs
    
    # s = fabs(u) + sqrt(a2)
    addsd %xmm3, %xmm5       # xmm5 = s = |u| + sqrt(a2)
    
    # R_i = s * lambda
    movsd 24(%rsp), %xmm6    # lambda
    mulsd %xmm6, %xmm5       # xmm5 = R_i
    
    # Compare R_i with R* (xmm4)
    # If R_i > R*, update R*
    comisd %xmm4, %xmm5
    jbe .Lskip_update
    
    movsd %xmm5, %xmm4       # R* = R_i
    
    .Lskip_update:
    incq %r12
    jmp .Lloop
    
    .Ldone:
    # R* is in xmm4
    # If R* == 0, return DBL_MAX
    # Else return cfl / R*
    
    # Check if R* == 0
    comisd %xmm4, %xmm4   # This doesn't help
    # Better: compare with 0
    xorps %xmm0, %xmm0
    ucomisd %xmm0, %xmm4   # if xmm4 > 0, ZF=0, PF=0; if xmm4==0, ZF=1
    je .Lreturn_max
    
    # cfl / R*
    movsd 8(%rsp), %xmm0   # cfl
    divsd %xmm4, %xmm0     # xmm0 = cfl / R*
    jmp .Lend
    
    .Lreturn_max:
    movsd LDBL_MAX(%rip), %xmm0
    
    .Lend:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .p2align 3
L1_0:
    .quad 0x3FF0000000000000  # 1.0
LDBL_MAX:
    .quad 0x7FEFFFFFFFFFFFFF  # DBL_MAX
.LCmask_sign:
    .quad 0x7FFFFFFFFFFFFFFF  # mask to clear sign bit
    .quad 0x7FFFFFFFFFFFFFFF
    .size L1_0, 8
    .size LDBL_MAX, 8
    .size .LCmask_sign, 16
