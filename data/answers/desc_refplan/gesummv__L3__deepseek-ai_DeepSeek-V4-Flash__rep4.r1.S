.globl gesummv
gesummv:
    pushq %rbp
    movq %rsp, %rbp
    
    /* Save registers we need */
    subq $24, %rsp
    movq %rdi, -8(%rbp)      /* n */
    movq %rsi, -16(%rbp)     /* A pointer */
    movq %rdx, -24(%rbp)     /* B pointer */
    
    /* Compute row stride: 8*n */
    leaq (%rdi,%rdi,8), %r11 /* r11 = n*8 */
    movq %r11, -32(%rbp)
    
    /* Vector count: n & -4 */
    movq %rdi, %rax
    andq $-4, %rax
    movq %rax, -40(%rbp)
    
    /* row index r10 = 0 */
    xorl %r10d, %r10d
    
.row_loop:
    cmpq %rdi, %r10
    jge .done_rows
    
    /* Clear accumulators in xmm2 and xmm3 */
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3
    
    /* Vector part: j = 0 to vector_count, step 4 */
    movq -40(%rbp), %r11
    testq %r11, %r11
    jz .vector_done
    xorl %eax, %eax
    
.vector_loop:
    /* Load x[j..j+3] */
    vmovupd (%r8,%rax,8), %ymm4
    
    /* A part: A_row[j..j+3] * x */
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    
    /* B part: B_row[j..j+3] * x */
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    
    addq $4, %rax
    cmpq %r11, %rax
    jl .vector_loop
    
.vector_done:
    /* Reduce A-sum from ymm2 to xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vzeroupper          /* Clear upper bits */
    
    /* Reduce B-sum from ymm3 to xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vzeroupper          /* Clear upper bits */
    
    /* Scalar tail: j = vector_count to n */
    movq -40(%rbp), %rax
    cmpq %rdi, %rax
    jge .scalar_done
    
.scalar_loop:
    /* A[i][j] * x[j] */
    vmovsd (%rsi,%rax,8), %xmm4
    vmulsd (%r8,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    
    /* B[i][j] * x[j] */
    vmovsd (%rdx,%rax,8), %xmm4
    vmulsd (%r8,%rax,8), %xmm4, %xmm4
    movapd %xmm4, %xmm5
    vaddsd %xmm4, %xmm3, %xmm3
    
    incq %rax
    cmpq %rdi, %rax
    jl .scalar_loop
    
.scalar_done:
    /* Store tmp[i] = A-sum */
    vmovsd %xmm2, (%rcx,%r10,8)
    
    /* y[i] = alpha * A-sum + beta * B-sum */
    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%r10,8)
    
    /* Advance row pointers */
    movq -32(%rbp), %r11
    addq %r11, %rsi
    addq %r11, %rdx
    
    /* Next row */
    incq %r10
    jmp .row_loop
    
.done_rows:
    vzeroupper
    movq %rbp, %rsp
    popq %rbp
    ret
