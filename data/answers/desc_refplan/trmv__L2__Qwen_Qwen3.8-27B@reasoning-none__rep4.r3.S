.text
.globl trmv

trmv:
    movq    %rdi, %r9       # r9 = n
    movq    %rsi, %r10      # r10 = L_base
    movq    %rdx, %r11      # r11 = x_base
    movq    %rcx, %r12      # r12 = y_base
    xorq    %r8, %r8        # r8 = i = 0
    
    # stride = 8*n
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, %r13      # r13 = stride

.Lrow_loop:
    cmpq    %r9, %r8
    jge     .Lend
    
    # nvec = (i+1) & ~3
    leaq    1(%r8), %rax
    andq    $-4, %rax, %r14
    
    vpxorq  %ymm0, %ymm0, %ymm0
    
    # Vector counter
    movq    %r14, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lscalar_start
    
    # Current L row pointer = L_base + i * stride
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r10, %rax), %r15
    
    movq    %r11, %rbx

.Lvec_loop:
    vmovapd 0(%r15), %ymm1
    vmulpd  0(%rbx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r15
    addq    $32, %rbx
    decq    %rcx
    jnz     .Lvec_loop

.Lscalar_start:
    # Reduce ymm0 to a scalar in xmm2
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vshufpd      $1, %xmm2, %xmm2, %xmm2
    vaddpd       %xmm2, %xmm2, %xmm2
    
    # Number of remaining scalar elements
    leaq    1(%r8), %rax
    subq    %r14, %rax
    testq   %rax, %rax
    jz      .Lstore_y

.Lscalar_loop:
    vmovsd  (%r15), %xmm4
    vmulsd  (%rbx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $8, %r15
    addq    $8, %rbx
    decq    %rax
    jnz     .Lscalar_loop

.Lstore_y:
    movq    %r8, %rax
    salq    $3, %rax
    leaq    (%r12, %rax), %rax
    movsd   %xmm2, (%rax)
    
    incq    %r8
    jmp     .Lrow_loop

.Lend:
    vzeroupper
    ret
