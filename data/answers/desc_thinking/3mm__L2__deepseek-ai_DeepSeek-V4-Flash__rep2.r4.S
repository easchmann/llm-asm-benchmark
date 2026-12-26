    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # r9=E, 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F
    # 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    
    # Save dimensions to callee-saved registers
    movq    %rdi, %r10        # ni
    movq    %rsi, %r11        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    
    # Load pointers
    movq    %r9, %r15         # E
    movq    16(%rbp), %rax    # A
    pushq   %rax
    movq    24(%rbp), %rax    # B
    pushq   %rax
    movq    32(%rbp), %rax    # F
    pushq   %rax
    movq    40(%rbp), %rax    # C
    pushq   %rax
    movq    48(%rbp), %rax    # D
    pushq   %rax
    movq    56(%rbp), %rax    # G
    pushq   %rax
    
    # Now stack layout (relative to rsp):
    # 0(%rsp) = G, 8(%rsp) = D, 16(%rsp) = C
    # 24(%rsp) = F, 32(%rsp) = B, 40(%rsp) = A
    
    # Step 1: Compute E = A * B  (ni x nj)
    # E is in r15, A at 40(%rsp), B at 32(%rsp)
    xorq    %rbx, %rbx        # i = 0
.L_E_i:
    cmpq    %r10, %rbx        # i < ni?
    jge     .L_after_E
    xorq    %rax, %rax        # j = 0
.L_E_j:
    cmpq    %r11, %rax        # j < nj?
    jge     .L_E_next_i
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorq    %rcx, %rcx        # k = 0
.L_E_k:
    cmpq    %r12, %rcx        # k < nk?
    jge     .L_E_store
    # A[i*nk + k]
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    movq    40(%rsp), %rsi    # A pointer
    movsd   (%rsi,%rdx,8), %xmm1
    # B[k*nj + j]
    movq    %rcx, %rdx
    imulq   %r11, %rdx
    addq    %rax, %rdx
    movq    32(%rsp), %rsi    # B pointer
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_E_k
.L_E_store:
    # store E[i*nj + j]
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %rax, %rdx
    movsd   %xmm0, (%r15,%rdx,8)
    incq    %rax
    jmp     .L_E_j
.L_E_next_i:
    incq    %rbx
    jmp     .L_E_i
.L_after_E:

    # Step 2: Compute F = C * D  (nj x nl)
    # C at 16(%rsp), D at 8(%rsp), F at 24(%rsp)
    xorq    %rbx, %rbx        # i = 0
.L_F_i:
    cmpq    %r11, %rbx        # i < nj?
    jge     .L_after_F
    xorq    %rax, %rax        # j = 0
.L_F_j:
    cmpq    %r13, %rax        # j < nl?
    jge     .L_F_next_i
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorq    %rcx, %rcx        # m = 0
.L_F_m:
    cmpq    %r14, %rcx        # m < nm?
    jge     .L_F_store
    # C[i*nm + m]
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    movq    16(%rsp), %rsi    # C pointer
    movsd   (%rsi,%rdx,8), %xmm1
    # D[m*nl + j]
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movq    8(%rsp), %rsi     # D pointer
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_F_m
.L_F_store:
    # store F[i*nl + j]
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movq    24(%rsp), %rsi    # F pointer
    movsd   %xmm0, (%rsi,%rdx,8)
    incq    %rax
    jmp     .L_F_j
.L_F_next_i:
    incq    %rbx
    jmp     .L_F_i
.L_after_F:

    # Step 3: G = E * F  (ni x nl)
    # E in r15, F at 24(%rsp), G at 0(%rsp)
    xorq    %rbx, %rbx        # i = 0
.L_G_i:
    cmpq    %r10, %rbx        # i < ni?
    jge     .done
    xorq    %rax, %rax        # j = 0
.L_G_j:
    cmpq    %r13, %rax        # j < nl?
    jge     .L_G_next_i
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorq    %rcx, %rcx        # k = 0
.L_G_k:
    cmpq    %r11, %rcx        # k < nj?
    jge     .L_G_store
    # E[i*nj + k]
    movq    %rbx, %rdx
    imulq   %r11, %rdx
    addq    %rcx, %rdx
    movsd   (%r15,%rdx,8), %xmm1
    # F[k*nl + j]
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movq    24(%rsp), %rsi    # F pointer
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_G_k
.L_G_store:
    # store G[i*nl + j]
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx
    movq    0(%rsp), %rsi     # G pointer
    movsd   %xmm0, (%rsi,%rdx,8)
    incq    %rax
    jmp     .L_G_j
.L_G_next_i:
    incq    %rbx
    jmp     .L_G_i

.done:
    addq    $48, %rsp         # remove 6 pushed pointers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
