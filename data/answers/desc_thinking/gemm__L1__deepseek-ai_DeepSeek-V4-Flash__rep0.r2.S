    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # store alpha, beta on stack
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)
    
    # save sizes in callee-saved regs
    movq    %rdi, %r15          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r12          # nk
    
    # pointer to C remains in rcx, A in r8, B in r9
    
    xorq    %r14, %r14          # i = 0
    
.Lrow_loop:
    cmpq    %r15, %r14
    jge     .Ldone
    
    # C_row = C + i*nj
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rcx,%rax,8), %r10
    
    # apply beta to row i
    movsd   -16(%rbp), %xmm6    # beta
    xorq    %rdi, %rdi          # j = 0
.Lbeta_loop:
    cmpq    %r13, %rdi
    jge     .Lbeta_done
    movsd   (%r10,%rdi,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, (%r10,%rdi,8)
    incq    %rdi
    jmp     .Lbeta_loop
    
.Lbeta_done:
    # A_row = A + i*nk
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r8,%rax,8), %r11
    
    # j = 0
    xorq    %rdi, %rdi
    
.Lcol_loop:
    cmpq    %r13, %rdi
    jge     .Lnext_row
    
    # check if we can do 4 at a time
    leaq    -3(%r13), %rax
    cmpq    %rax, %rdi
    jg      .Lcol_scalar
    
    # vectorized 4-column block
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator = 0
    xorq    %rsi, %rsi             # k = 0
    
.Lk_loop_vec:
    cmpq    %r12, %rsi
    jge     .Lk_done_vec
    
    # a = A[i][k]
    vbroadcastsd (%r11,%rsi,8), %ymm5
    
    # B[k][j..j+3]
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %rbx
    vmovupd (%rbx,%rdi,8), %ymm6
    
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    
    incq    %rsi
    jmp     .Lk_loop_vec
    
.Lk_done_vec:
    # multiply by alpha, add to C (which already has beta*C)
    vbroadcastsd -8(%rbp), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r10,%rdi,8), %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rdi,8)
    
    addq    $4, %rdi
    jmp     .Lcol_loop
    
.Lcol_scalar:
    # scalar tail
    movsd   (%r10,%rdi,8), %xmm4
    xorq    %rsi, %rsi
    
.Lk_loop_scalar:
    cmpq    %r12, %rsi
    jge     .Lk_done_scalar
    
    movsd   (%r11,%rsi,8), %xmm5
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %rbx
    movsd   (%rbx,%rdi,8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4
    
    incq    %rsi
    jmp     .Lk_loop_scalar
    
.Lk_done_scalar:
    movsd   -8(%rbp), %xmm5
    mulsd   %xmm5, %xmm4
    movsd   %xmm4, (%r10,%rdi,8)
    
    incq    %rdi
    jmp     .Lcol_loop
    
.Lnext_row:
    incq    %r14
    jmp     .Lrow_loop
    
.Ldone:
    # Restore callee-saved registers in reverse order
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .size gemm, .-gemm
