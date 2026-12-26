.text
.globl scal
.type scal, @function
scal:
    movq %rdi, %rax        # rax = n
    movq %rsi, %r8         # r8 = x
    
    # Handle odd count: process first element scalar
    testq $1, %rax
    jne .Lhas_odd
    
    # n is even, skip odd handling
    jmp .Lbefore_broadcast

.Lhas_odd:
    movsd (%r8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r8)
    addq $8, %r8
    subq $1, %rax

.Lbefore_broadcast:
    # Broadcast a to both lanes of xmm2
    movsd %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2
    
    # Check if any elements remain
    cmpq $0, %rax
    je .Lend
    
.Lloop:
    movupd (%r8), %xmm1
    mulpd %xmm2, %xmm1
    movupd %xmm1, (%r8)
    addq $16, %r8
    subq $2, %rax
    cmpq $0, %rax
    jg .Lloop
    
.Lend:
    ret
.size scal, .-scal
