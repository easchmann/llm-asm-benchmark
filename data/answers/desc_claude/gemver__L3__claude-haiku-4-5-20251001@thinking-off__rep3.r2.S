/* gemver implementation in x86-64 assembly */

.globl gemver

gemver:
    /* Arguments (System V AMD64 ABI):
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8 = u2
       r9 = v2
       [rsp+8] = w (after return address)
       [rsp+16] = x
       [rsp+24] = y
       [rsp+32] = z
    */
    
    pushq %rbp
    movq %rsp, %rbp
    subq $80, %rsp
    
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    /* Save arguments to stack for later use */
    movq %rdi, -8(%rbp)         /* n */
    movsd %xmm0, -16(%rbp)      /* alpha */
    movsd %xmm1, -24(%rbp)      /* beta */
    movq %rsi, -32(%rbp)        /* A */
    movq %rdx, -40(%rbp)        /* u1 */
    movq %rcx, -48(%rbp)        /* v1 */
    movq %r8, -56(%rbp)         /* u2 */
    movq %r9, -64(%rbp)         /* v2 */
    
    /* Load w, x, y, z from stack (they are above rbp) */
    movq 16(%rbp), %r12         /* w at [rsp+8] after pushq %rbp = [rbp+8] */
    movq 24(%rbp), %r13         /* x */
    movq 32(%rbp), %r14         /* y */
    movq 40(%rbp), %r15         /* z */
    
    movq -8(%rbp), %rdi         /* n */
    movq -32(%rbp), %rsi        /* A */
    movq -40(%rbp), %rdx        /* u1 */
    movq -48(%rbp), %rcx        /* v1 */
    
    /* Phase 1: Update A with outer product of u1 and v1 */
    xorq %r10, %r10             /* i = 0 */
.loop1_i:
    cmpq %rdi, %r10
    jge .loop1_done
    
    vmovsd (%rdx,%r10,8), %xmm2 /* u1[i] */
    xorq %r11, %r11             /* j = 0 */
    
.loop1_j:
    cmpq %rdi, %r11
    jge .loop1_j_done
    
    /* A[i*n + j] += u1[i] * v1[j] */
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    vmovsd (%rsi,%rax,8), %xmm3
    vmovsd (%rcx,%r11,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rax,8)
    
    incq %r11
    jmp .loop1_j
    
.loop1_j_done:
    incq %r10
    jmp .loop1_i
    
.loop1_done:
    /* Phase 2: Update A with outer product of u2 and v2 */
    movq -56(%rbp), %rdx        /* u2 */
    movq -64(%rbp), %rcx        /* v2 */
    
    xorq %r10, %r10             /* i = 0 */
.loop2_i:
    cmpq %rdi, %r10
    jge .loop2_done
    
    vmovsd (%rdx,%r10,8), %xmm2 /* u2[i] */
    xorq %r11, %r11             /* j = 0 */
    
.loop2_j:
    cmpq %rdi, %r11
    jge .loop2_j_done
    
    /* A[i*n + j] += u2[i] * v2[j] */
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    vmovsd (%rsi,%rax,8), %xmm3
    vmovsd (%rcx,%r11,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rsi,%rax,8)
    
    incq %r11
    jmp .loop2_j
    
.loop2_j_done:
    incq %r10
    jmp .loop2_i
    
.loop2_done:
    /* Phase 3: x = x + beta * A^T * y */
    movsd -24(%rbp), %xmm1      /* beta */
    
    xorq %r10, %r10             /* j = 0 (for A^T rows) */
.loop3_j:
    cmpq %rdi, %r10
    jge .loop3_done
    
    vxorpd %xmm2, %xmm2, %xmm2  /* sum = 0 */
    xorq %r11, %r11             /* i = 0 */
    
.loop3_i:
    cmpq %rdi, %r11
    jge .loop3_i_done
    
    /* sum += A[i*n + j] * y[i] */
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r10, %rax
    vmovsd (%rsi,%rax,8), %xmm3
    vmovsd (%r14,%r11,8), %xmm4 /* y[i] */
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    incq %r11
    jmp .loop3_i
    
.loop3_i_done:
    /* x[j] += beta * sum */
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%r13,%r10,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r13,%r10,8)
    
    incq %r10
    jmp .loop3_j
    
.loop3_done:
    /* Phase 4: x = x + z */
    xorq %r10, %r10             /* i = 0 */
.loop4:
    cmpq %rdi, %r10
    jge .loop4_done
    
    vmovsd (%r13,%r10,8), %xmm2 /* x[i] */
    vmovsd (%r15,%r10,8), %xmm3 /* z[i] */
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%r10,8)
    
    incq %r10
    jmp .loop4
    
.loop4_done:
    /* Phase 5: w = w + alpha * A * x */
    movsd -16(%rbp), %xmm0      /* alpha */
    
    xorq %r10, %r10             /* i = 0 */
.loop5_i:
    cmpq %rdi, %r10
    jge .loop5_done
    
    vxorpd %xmm2, %xmm2, %xmm2  /* sum = 0 */
    xorq %r11, %r11             /* j = 0 */
    
.loop5_j:
    cmpq %rdi, %r11
    jge .loop5_j_done
    
    /* sum += A[i*n + j] * x[j] */
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r11, %rax
    vmovsd (%rsi,%rax,8), %xmm3
    vmovsd (%r13,%r11,8), %xmm4 /* x[j] */
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    incq %r11
    jmp .loop5_j
    
.loop5_j_done:
    /* w[i] += alpha * sum */
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r12,%r10,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r12,%r10,8)
    
    incq %r10
    jmp .loop5_i
    
.loop5_done:
    /* Restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret
