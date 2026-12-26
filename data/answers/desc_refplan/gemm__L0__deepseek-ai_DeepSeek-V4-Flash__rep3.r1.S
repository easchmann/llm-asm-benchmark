    .text
    .globl  gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# Args: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
#       xmm0=alpha, xmm1=beta

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack

    # Save parameters in callee-saved registers
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %r15         # r15 = C base
    
    # vbroadcastsd needs a memory operand or xmm, so we'll keep beta in xmm1
    # and broadcast when needed
    
    # Compute nj_aligned = nj & ~3
    movq    %r13, %rbx
    andq    $-4, %rbx          # rbx = nj_aligned
    
    # rbp will track current row of C
    movq    %r15, %rbp         # rbp = C current row
    
    # rdi will track current row of A
    movq    %r8, %rdi          # rdi = A
    
    # Outer loop over i
    xorl    %r8d, %r8d         # i = 0
.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Ldone
    
    # Scale C[i][*] by beta
    xorl    %eax, %eax         # j = 0
.Lscale_vec:
    cmpq    %rbx, %rax
    jge     .Lscale_scalar
    vmovupd (%rbp,%rax,8), %ymm3
    vbroadcastsd %xmm1, %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
    
.Lscale_scalar:
    cmpq    %r13, %rax
    jge     .Lk_loop_setup
    movsd   (%rbp,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbp,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar
    
.Lk_loop_setup:
    # r9 = B, starts at k=0
    movq    %r9, %r10          # r10 = current row of B
    xorl    %r11d, %r11d       # k = 0
    
.Lk_loop:
    cmpq    %r14, %r11
    jge     .Lnext_row
    
    # Compute s = alpha * A[i][k]
    movsd   (%rdi,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2       # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm6  # ymm6 = s broadcast
    
    # Inner loop over j, vector part
    xorl    %eax, %eax
.Lvec_k:
    cmpq    %rbx, %rax
    jge     .Lscalar_k
    vmovupd (%rbp,%rax,8), %ymm3   # C
    vmovupd (%r10,%rax,8), %ymm4   # B
    vmulpd  %ymm6, %ymm4, %ymm5    # s * B
    vaddpd  %ymm5, %ymm3, %ymm3    # C + s*B
    vmovupd %ymm3, (%rbp,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_k
    
.Lscalar_k:
    cmpq    %r13, %rax
    jge     .Lk_inc
    movsd   (%rbp,%rax,8), %xmm3   # C
    movsd   (%r10,%rax,8), %xmm4   # B
    mulsd   %xmm2, %xmm4           # s * B
    addsd   %xmm4, %xmm3           # C + s*B
    movsd   %xmm3, (%rbp,%rax,8)
    incq    %rax
    jmp     .Lscalar_k
    
.Lk_inc:
    incq    %r11
    # Advance B row pointer by nj elements (8*nj bytes)
    imulq   $8, %r13, %rax
    addq    %rax, %r10
    jmp     .Lk_loop
    
.Lnext_row:
    # Advance C row pointer by nj elements
    imulq   $8, %r13, %rax
    addq    %rax, %rbp
    # Advance A row pointer by nk elements
    imulq   $8, %r14, %rax
    addq    %rax, %rdi
    incq    %r8
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
