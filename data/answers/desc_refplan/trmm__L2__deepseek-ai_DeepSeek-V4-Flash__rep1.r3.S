    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    # Parameters: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    # Save m and n
    movq    %rdi, %r13          # m
    movq    %rsi, %r14          # n
    
    # Prepare alpha broadcast
    vbroadcastsd %xmm0, %ymm0
    
    # Compute n & -4 into r12d (vector count)
    movl    %esi, %r12d
    andl    $-4, %r12d
    
    # r9 = i = 0
    xorl    %r9d, %r9d
    
.Lrow_loop:
    cmpq    %r13, %r9
    jge     .Ldone
    
    # r8 = &B[i][0] = B + 8*n*i
    movq    %rcx, %r8
    movq    %r9, %rax
    imulq   %r14, %rax          # i*n
    shlq    $3, %rax            # *8
    addq    %rax, %r8
    
    # r11 = k = i+1
    leaq    1(%r9), %r11
    
.Lk_loop:
    cmpq    %r13, %r11
    jge     .Lscale
    
    # Compute address of A[k][i] = A + 8*(k*m+i)
    movq    %r11, %rax
    imulq   %r13, %rax          # k*m
    addq    %r9, %rax           # + i
    leaq    (%rdx,%rax,8), %rax # A + 8*(k*m+i)
    
    # Broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2
    
    # Compute address of B[k][0] = B + 8*n*k
    movq    %r11, %r10
    imulq   %r14, %r10          # k*n
    shlq    $3, %r10
    leaq    (%rcx,%r10), %r10   # r10 = &B[k][0]
    
    # Vector part j = 0 .. r12-1
    xorl    %ebx, %ebx          # j = 0
    
.Lvec_loop:
    cmpl    %r12d, %ebx
    jge     .Lscalar_tail
    
    vmovupd (%r8,%rbx,8), %ymm3      # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4      # A[k][i] * B[k][j]
    vaddpd  %ymm4, %ymm3, %ymm3      # +=
    vmovupd %ymm3, (%r8,%rbx,8)
    
    addl    $4, %ebx
    jmp     .Lvec_loop
    
.Lscalar_tail:
    cmpq    %r14, %rbx
    jge     .Lk_done
    
.Lscalar_loop:
    vmovsd  (%r8,%rbx,8), %xmm3      # B[i][j]
    vmovsd  (%r10,%rbx,8), %xmm4     # B[k][j]
    # Extract scalar from ymm2 (low 64 bits)
    vmovq   %xmm2, %xmm5             # Move low 64 bits of ymm2 to xmm5
    vmulsd  %xmm5, %xmm4, %xmm4      # A[k][i] * B[k][j]
    vaddsd  %xmm4, %xmm3, %xmm3      # +=
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lscalar_loop
    
.Lk_done:
    incq    %r11
    jmp     .Lk_loop
    
.Lscale:
    # Multiply row i by alpha
    xorl    %ebx, %ebx
.Lscale_vec:
    cmpl    %r12d, %ebx
    jge     .Lscale_tail
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addl    $4, %ebx
    jmp     .Lscale_vec
    
.Lscale_tail:
    cmpq    %r14, %rbx
    jge     .Lnext_row
.Lscale_scalar:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %r14, %rbx
    jl      .Lscale_scalar
    
.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
