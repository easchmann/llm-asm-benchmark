.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, xmm0 = alpha, xmm1 = beta
# r8 = tmp, r9 = A
# B, C, D are on the stack

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load B, C, D from stack
    mov 16(%rbp), %r10      # B pointer
    mov 24(%rbp), %r11      # C pointer
    mov 32(%rbp), %r12      # D pointer
    
    # Save alpha and beta in xmm2 and xmm3
    movsd %xmm0, %xmm2     # alpha
    movsd %xmm1, %xmm3     # beta
    
    # First loop: compute tmp = alpha * A * B
    # for (long i = 0; i < ni; i++)
    #     for (long j = 0; j < nj; j++) {
    #         tmp[i * nj + j] = 0.0;
    #         for (long k = 0; k < nk; k++)
    #             tmp[i * nj + j] += alpha * A[i * nk + k] * B[k * nj + j];
    #     }
    
    xor %r13, %r13         # i = 0
loop_i1:
    cmp %rdi, %r13         # if (i >= ni) break
    jge loop_i1_end
    
    xor %r14, %r14         # j = 0
loop_j1:
    cmp %rsi, %r14         # if (j >= nj) break
    jge loop_j1_end
    
    # tmp[i * nj + j] = 0.0
    mov %r13, %rax
    imul %rsi, %rax        # i * nj
    add %r14, %rax         # i * nj + j
    pxor %xmm4, %xmm4     # sum = 0.0
    
    # for (long k = 0; k < nk; k++)
    xor %r15, %r15         # k = 0
loop_k1:
    cmp %rdx, %r15         # if (k >= nk) break
    jge loop_k1_end
    
    # A[i * nk + k]
    mov %r13, %rbx
    imul %rdx, %rbx        # i * nk
    add %r15, %rbx         # i * nk + k
    movsd (%r9,%rbx,8), %xmm5
    
    # B[k * nj + j]
    mov %r15, %rbx
    imul %rsi, %rbx        # k * nj
    add %r14, %rbx         # k * nj + j
    movsd (%r10,%rbx,8), %xmm6
    
    # sum += alpha * A[i*nk+k] * B[k*nj+j]
    mulsd %xmm2, %xmm5     # alpha * A[i*nk+k]
    mulsd %xmm6, %xmm5     # alpha * A[i*nk+k] * B[k*nj+j]
    addsd %xmm5, %xmm4
    
    inc %r15
    jmp loop_k1
loop_k1_end:
    
    # tmp[i*nj+j] = sum
    movsd %xmm4, (%r8,%rax,8)
    
    inc %r14
    jmp loop_j1
loop_j1_end:
    
    inc %r13
    jmp loop_i1
loop_i1_end:
    
    # Second loop: update D
    # for (long i = 0; i < ni; i++)
    #     for (long j = 0; j < nl; j++) {
    #         D[i * nl + j] *= beta;
    #         for (long k = 0; k < nj; k++)
    #             D[i * nl + j] += tmp[i * nj + k] * C[k * nl + j];
    #     }
    
    xor %r13, %r13         # i = 0
loop_i2:
    cmp %rdi, %r13         # if (i >= ni) break
    jge loop_i2_end
    
    xor %r14, %r14         # j = 0
loop_j2:
    cmp %rcx, %r14         # if (j >= nl) break
    jge loop_j2_end
    
    # D[i * nl + j]
    mov %r13, %rax
    imul %rcx, %rax        # i * nl
    add %r14, %rax         # i * nl + j
    
    # D[i*nl+j] *= beta
    movsd (%r12,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    
    # for (long k = 0; k < nj; k++)
    xor %r15, %r15         # k = 0
loop_k2:
    cmp %rsi, %r15         # if (k >= nj) break
    jge loop_k2_end
    
    # tmp[i * nj + k]
    mov %r13, %rbx
    imul %rsi, %rbx        # i * nj
    add %r15, %rbx         # i * nj + k
    movsd (%r8,%rbx,8), %xmm5
    
    # C[k * nl + j]
    mov %r15, %rbx
    imul %rcx, %rbx        # k * nl
    add %r14, %rbx         # k * nl + j
    movsd (%r11,%rbx,8), %xmm6
    
    # D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r15
    jmp loop_k2
loop_k2_end:
    
    # Store back D[i*nl+j]
    movsd %xmm4, (%r12,%rax,8)
    
    inc %r14
    jmp loop_j2
loop_j2_end:
    
    inc %r13
    jmp loop_i2
loop_i2_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
