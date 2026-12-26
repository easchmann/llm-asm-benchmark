.section .text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F, const double *C,
#          const double *D, double *G)
#
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    
    # Save E and nl on the stack
    movq %r9, (%rsp)      # E pointer
    movq %rcx, 8(%rsp)    # nl value
    
    # Load input pointers for Step 1
    movq 16(%rbp), %r10   # A
    movq 24(%rbp), %r11   # B
    
    # Step 1: E = A * B (ni x nk * nk x nj = ni x nj)
    xorq %rax, %rax       # i loop counter
.L1_i:
    cmpq %rdi, %rax       # i < ni?
    jge .L1_i_end
    
    xorq %rbx, %rbx       # j loop counter
.L1_j:
    cmpq %rsi, %rbx       # j < nj?
    jge .L1_j_end
    
    pxor %xmm0, %xmm0     # accumulator = 0
    xorq %rcx, %rcx       # k loop counter
    
.L1_k:
    cmpq %rdx, %rcx       # k < nk?
    jge .L1_k_end
    
    # Load A[i*nk+k]
    movq %rax, %r12
    imulq %rdx, %r12
    addq %rcx, %r12
    movsd (%r10, %r12, 8), %xmm1
    
    # Load B[k*nj+j]
    movq %rcx, %r12
    imulq %rsi, %r12
    addq %rbx, %r12
    movsd (%r11, %r12, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L1_k
    
.L1_k_end:
    # Store E[i*nj+j]
    movq %rax, %r12
    imulq %rsi, %r12
    addq %rbx, %r12
    movq (%rsp), %r13     # Load E pointer
    movsd %xmm0, (%r13, %r12, 8)
    
    incq %rbx
    jmp .L1_j
    
.L1_j_end:
    incq %rax
    jmp .L1_i
    
.L1_i_end:
    
    # Step 2: F = C * D (nj x nm * nm x nl = nj x nl)
    movq 40(%rbp), %r10   # C
    movq 48(%rbp), %r11   # D
    movq 32(%rbp), %r12   # F (output)
    
    movq 8(%rsp), %r13    # Load nl
    
    xorq %rax, %rax       # i loop counter
.L2_i:
    cmpq %rsi, %rax       # i < nj?
    jge .L2_i_end
    
    xorq %rbx, %rbx       # j loop counter
.L2_j:
    cmpq %r13, %rbx       # j < nl?
    jge .L2_j_end
    
    pxor %xmm0, %xmm0     # accumulator = 0
    xorq %rcx, %rcx       # k loop counter
    
.L2_k:
    cmpq %r8, %rcx        # k < nm?
    jge .L2_k_end
    
    # Load C[i*nm+k]
    movq %rax, %r14
    imulq %r8, %r14
    addq %rcx, %r14
    movsd (%r10, %r14, 8), %xmm1
    
    # Load D[k*nl+j]
    movq %rcx, %r14
    imulq %r13, %r14
    addq %rbx, %r14
    movsd (%r11, %r14, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L2_k
    
.L2_k_end:
    # Store F[i*nl+j]
    movq %rax, %r14
    imulq %r13, %r14
    addq %rbx, %r14
    movsd %xmm0, (%r12, %r14, 8)
    
    incq %rbx
    jmp .L2_j
    
.L2_j_end:
    incq %rax
    jmp .L2_i
    
.L2_i_end:
    
    # Step 3: G = E * F (ni x nj * nj x nl = ni x nl)
    movq 56(%rbp), %r15   # G (output)
    movq (%rsp), %r13     # E (input)
    movq 8(%rsp), %r14    # nl
    movq 32(%rbp), %r12   # F (input)
    
    xorq %rax, %rax       # i loop counter
.L3_i:
    cmpq %rdi, %rax       # i < ni?
    jge .L3_i_end
    
    xorq %rbx, %rbx       # j loop counter
.L3_j:
    cmpq %r14, %rbx       # j < nl?
    jge .L3_j_end
    
    pxor %xmm0, %xmm0     # accumulator = 0
    xorq %rcx, %rcx       # k loop counter
    
.L3_k:
    cmpq %rsi, %rcx       # k < nj?
    jge .L3_k_end
    
    # Load E[i*nj+k]
    movq %rax, %r10
    imulq %rsi, %r10
    addq %rcx, %r10
    movsd (%r13, %r10, 8), %xmm1
    
    # Load F[k*nl+j]
    movq %rcx, %r10
    imulq %r14, %r10
    addq %rbx, %r10
    movsd (%r12, %r10, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %rcx
    jmp .L3_k
    
.L3_k_end:
    # Store G[i*nl+j]
    movq %rax, %r10
    imulq %r14, %r10
    addq %rbx, %r10
    movsd %xmm0, (%r15, %r10, 8)
    
    incq %rbx
    jmp .L3_j
    
.L3_j_end:
    incq %rax
    jmp .L3_i
    
.L3_i_end:
    
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
