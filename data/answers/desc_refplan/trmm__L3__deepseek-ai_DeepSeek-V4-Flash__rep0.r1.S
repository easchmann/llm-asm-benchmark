    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    # broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # r12 = n & -4 (vector column count)
    movq    %rsi, %r12
    andq    $-4, %r12
    
    # r9 = i = 0
    xorl    %r9d, %r9d
    
.Lrow_loop:
    cmpq    %rdi, %r9
    jge     .Ldone
    
    # r8 = B + 8*n*i
    movq    %rcx, %r8
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r8
    
    # k = i+1
    movq    %r9, %r11
    incq    %r11
    
    cmpq    %rdi, %r11
    jge     .Lscale_row
    
.Lk_loop:
    # rax = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # r10 = B + 8*n*k
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r10
    
    # vector part
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscalar_tail
    
.Lvec_loop:
    vmovupd (%r10,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)
    
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lvec_loop
    
.Lscalar_tail:
    cmpq    %rsi, %rbx
    jge     .Lnext_k
    
.Lscalar_loop:
    movsd   (%r10,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r8,%rbx,8), %xmm3
    movsd   %xmm3, (%r8,%rbx,8)
    
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscalar_loop
    
.Lnext_k:
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lk_loop
    
.Lscale_row:
    # scale row i by alpha
    xorl    %ebx, %ebx
    cmpq    %r12, %rbx
    jge     .Lscale_scalar
    
.Lscale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .Lscale_vec
    
.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_row
    
.Lscale_scalar_loop:
    movsd   (%r8,%rbx,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rbx,8)
    
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .Lscale_scalar_loop
    
.Lnext_row:
    incq    %r9
    jmp     .Lrow_loop
    
.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
