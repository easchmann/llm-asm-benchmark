    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save alpha and beta
    vmovapd %xmm0, %xmm6        # save alpha
    vmovapd %xmm1, %xmm7        # save beta
    
    # Save input arguments
    movq    %rdi, %rbp          # ni
    movq    %rsi, %r12          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r15          # C
    movq    %r8, %r14           # A
    movq    %r9, %r11           # B (saved for later use)
    
    # Compute vector limit for columns
    movq    %r12, %rbx
    andq    $-4, %rbx           # vector limit (nj rounded down to multiple of 4)
    
    # Broadcast beta to vector
    vbroadcastsd %xmm7, %ymm5   # ymm5 = beta broadcast
    
    # Row loop
    xorl    %edi, %edi          # i = 0
.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Ldone
    
    # --- Scale C row by beta ---
    movq    %r15, %rax          # C row pointer
    xorl    %ecx, %ecx          # j = 0
    
    # Vector part for beta scaling
.Lbeta_vec:
    cmpq    %rbx, %rcx
    jge     .Lbeta_scalar_start
    vmovupd (%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    addq    $4, %rcx
    jmp     .Lbeta_vec

.Lbeta_scalar_start:
    # Scalar part for beta scaling
.Lbeta_scalar:
    cmpq    %r12, %rcx
    jge     .Lbeta_done
    movsd   (%rax), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    incq    %rcx
    jmp     .Lbeta_scalar

.Lbeta_done:
    # --- k loop ---
    xorl    %r10d, %r10d        # k = 0
    movq    %r11, %rdx          # B row pointer (reset for each row of A)
    
.Lk_loop:
    cmpq    %r13, %r10
    jge     .Lrow_next
    
    # Compute s = alpha * A[i][k]
    movsd   (%r14,%r10,8), %xmm0
    mulsd   %xmm6, %xmm0        # s = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm2   # ymm2 = s broadcast
    
    # Vector part for updating C
    movq    %r15, %rax          # C row pointer
    movq    %rdx, %rsi          # B row pointer
    xorl    %ecx, %ecx          # j = 0
    
.Lk_vec:
    cmpq    %rbx, %rcx
    jge     .Lk_scalar_start
    vmovupd (%rax), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %rsi
    addq    $4, %rcx
    jmp     .Lk_vec

.Lk_scalar_start:
    # Scalar part for remaining columns
.Lk_scalar:
    cmpq    %r12, %rcx
    jge     .Lk_done
    movsd   (%rax), %xmm3
    movsd   (%rsi), %xmm4
    mulsd   %xmm0, %xmm4        # s * B[k][j]
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    incq    %rcx
    jmp     .Lk_scalar

.Lk_done:
    incq    %r10                # k++
    addq    %r12, %rdx          # advance B row pointer by nj*8 bytes
    jmp     .Lk_loop

.Lrow_next:
    # Advance pointers for next row of C and A
    imulq   $8, %r12, %rax
    addq    %rax, %r15          # C row += nj * 8
    imulq   $8, %r13, %rax
    addq    %rax, %r14          # A row += nk * 8
    incq    %rdi                # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemm, .-gemm
