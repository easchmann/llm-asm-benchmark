.globl lu
lu:
    # %rdi = n
    # %rsi = A (pointer to doubles)
    # %rdx = ipiv (pointer to longs)
    
    pushq %r12
    pushq %r13
    
    xorq %rax, %rax      # return value = 0 (no zero column yet)
    testq %rdi, %rdi
    jle .done_restore
    
    xorq %r8, %r8        # k = 0
    
.col_loop:
    cmpq %rdi, %r8
    jge .done_restore
    
    # Find pivot row p with max |A[p][k]|, p in [k, n)
    movq %r8, %r9        # p = k
    
    # Compute |A[k][k]|
    movq %r8, %r10
    imulq %rdi, %r10
    addq %r8, %r10       # r10 = k*n + k
    movsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm1, %xmm2
    jae .kpos
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm1
.kpos:
    
    movq %r8, %r11
    addq $1, %r11
    
.fploop:
    cmpq %rdi, %r11
    jge .fpdone
    
    movq %r11, %r10
    imulq %rdi, %r10
    addq %r8, %r10
    movsd (%rsi, %r10, 8), %xmm0
    
    # Compute |A[r11][k]|
    movsd %xmm0, %xmm2
    xorpd %xmm3, %xmm3
    comisd %xmm2, %xmm3
    jae .rpos
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm2
.rpos:
    
    comisd %xmm1, %xmm2
    jbe .fpcont
    
    movsd %xmm2, %xmm1
    movq %r11, %r9
    
.fpcont:
    addq $1, %r11
    jmp .fploop
    
.fpdone:
    # Check if pivot is zero
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    je .zpiv
    
    # Non-zero pivot: store, swap, divide, eliminate
    
    # Store pivot
    movq %r9, (%rdx, %r8, 8)
    
    # Swap rows if needed
    cmpq %r8, %r9
    je .noswap
    
    movq %r8, %r10
    imulq %rdi, %r10
    movq %r9, %r11
    imulq %rdi, %r11
    
    xorq %r12, %r12
.swloop:
    cmpq %rdi, %r12
    jge .noswap
    
    movq %r10, %r13
    addq %r12, %r13
    movsd (%rsi, %r13, 8), %xmm0
    
    movq %r11, %r13
    addq %r12, %r13
    movsd (%rsi, %r13, 8), %xmm1
    
    movq %r10, %r13
    addq %r12, %r13
    movsd %xmm1, (%rsi, %r13, 8)
    
    movq %r11, %r13
    addq %r12, %r13
    movsd %xmm0, (%rsi, %r13, 8)
    
    addq $1, %r12
    jmp .swloop
    
.noswap:
    # Divide column
    movq %r8, %r10
    imulq %rdi, %r10
    addq %r8, %r10
    movsd (%rsi, %r10, 8), %xmm0
    
    movq %r8, %r11
    addq $1, %r11
    
.divloop:
    cmpq %rdi, %r11
    jge .divdone
    
    movq %r11, %r10
    imulq %rdi, %r10
    addq %r8, %r10
    movsd (%rsi, %r10, 8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r10, 8)
    
    addq $1, %r11
    jmp .divloop
    
.divdone:
    # Eliminate below: A[i][j] -= A[i][k] * A[k][j]
    movq %r8, %r11
    addq $1, %r11
    
.erow:
    cmpq %rdi, %r11
    jge .nextcol
    
    movq %r8, %r12
    addq $1, %r12
    
.ecol:
    cmpq %rdi, %r12
    jge .erow2
    
    movq %r11, %r10
    imulq %rdi, %r10
    addq %r8, %r10
    movsd (%rsi, %r10, 8), %xmm0
    
    movq %r8, %r10
    imulq %rdi, %r10
    addq %r12, %r10
    movsd (%rsi, %r10, 8), %xmm1
    
    mulsd %xmm1, %xmm0
    
    movq %r11, %r10
    imulq %rdi, %r10
    addq %r12, %r10
    movsd (%rsi, %r10, 8), %xmm1
    
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rsi, %r10, 8)
    
    addq $1, %r12
    jmp .ecol
    
.erow2:
    addq $1, %r11
    jmp .erow
    
.zpiv:
    # Mark first zero column if not already marked
    testq %rax, %rax
    jnz .nextcol
    movq %r8, %rax
    addq $1, %rax
    
.nextcol:
    addq $1, %r8
    jmp .col_loop
    
.done_restore:
    popq %r13
    popq %r12
    ret
