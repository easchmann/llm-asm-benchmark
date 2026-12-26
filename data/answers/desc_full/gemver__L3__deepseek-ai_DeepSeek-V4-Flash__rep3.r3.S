.text
.globl gemver
.type gemver, @function

gemver:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = A */
    movq    %rdx, %r14          /* r14 = u1 */
    movq    %rcx, %r15          /* r15 = v1 */
    movq    %r8,  %rbx          /* rbx = u2 */
    movq    %r9,  %rsi          /* rsi = v2 */
    
    /* Save alpha and beta in xmm12, xmm13 */
    vmovsd  %xmm0, %xmm12, %xmm12
    vmovsd  %xmm1, %xmm13, %xmm13
    
    /* Load w, x, y, z from stack into memory */
    movq    16(%rbp), %r8       /* r8 = w */
    movq    24(%rbp), %r9       /* r9 = x */
    movq    32(%rbp), %r10      /* r10 = y */
    movq    40(%rbp), %r11      /* r11 = z */
    
    /* Need to preserve w, x, y, z pointers - save on stack */
    subq    $32, %rsp
    movq    %r8, 0(%rsp)
    movq    %r9, 8(%rsp)
    movq    %r10, 16(%rsp)
    movq    %r11, 24(%rsp)
    
    /* ---------- Step 1: A += u1*v1^T + u2*v2^T ---------- */
    xorq    %r8, %r8            /* i = 0 */
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    
    /* Compute row base: A + i*n */
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi /* rdi = &A[i][0] */
    
    /* Load u1[i] and u2[i] */
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rbx,%r8,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    xorq    %r9, %r9            /* j = 0 */
.L1_j:
    cmpq    %r12, %r9
    jge     .L1_next_i
    
    /* Load v1[j], v2[j] */
    vmovsd  (%r15,%r9,8), %xmm2
    vmovsd  (%rsi,%r9,8), %xmm3
    
    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    vmovsd  (%rdi,%r9,8), %xmm4
    vfmadd231sd %xmm2, %xmm0, %xmm4
    vfmadd231sd %xmm3, %xmm1, %xmm4
    vmovsd  %xmm4, (%rdi,%r9,8)
    
    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:
    
    /* Restore w, x, y, z pointers from stack */
    movq    0(%rsp), %r8        /* r8 = w */
    movq    8(%rsp), %r9        /* r9 = x */
    movq    16(%rsp), %r10      /* r10 = y */
    movq    24(%rsp), %r11      /* r11 = z */
    
    /* ---------- Step 2: x = beta * A^T * y + z ---------- */
    xorq    %r14, %r14          /* i = 0 */
.L2_i:
    cmpq    %r12, %r14
    jge     .L2_done
    
    vxorpd  %xmm0, %xmm0, %xmm0 /* sum = 0 */
    xorq    %r15, %r15          /* j = 0 */
.L2_j:
    cmpq    %r12, %r15
    jge     .L2_sum_done
    
    /* A[j][i] = A[j*n + i] */
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r10,%r15,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    
    incq    %r15
    jmp     .L2_j
.L2_sum_done:
    vmulsd  %xmm13, %xmm0, %xmm0  /* beta * sum */
    vaddsd  (%r11,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r14,8)
    
    incq    %r14
    jmp     .L2_i
.L2_done:
    
    /* ---------- Step 3: w += alpha * A * x ---------- */
    xorq    %r14, %r14         /* i = 0 */
.L3_i:
    cmpq    %r12, %r14
    jge     .L3_done
    
    vxorpd  %xmm0, %xmm0, %xmm0 /* sum = 0 */
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi /* &A[i][0] */
    xorq    %r15, %r15         /* j = 0 */
.L3_j:
    cmpq    %r12, %r15
    jge     .L3_sum_done
    
    vmovsd  (%rdi,%r15,8), %xmm1
    vmovsd  (%r9,%r15,8),  %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    
    incq    %r15
    jmp     .L3_j
.L3_sum_done:
    vmulsd  %xmm12, %xmm0, %xmm0  /* alpha * sum */
    vaddsd  (%r8,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r14,8)
    
    incq    %r14
    jmp     .L3_i
.L3_done:
    
    /* Restore stack */
    addq    $32, %rsp
    
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
