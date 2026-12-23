    .globl mvt

    .text
    .p2align 4

mvt:
    # System V calling convention:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    
    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %rbx           # rbx = y_2
    movq    %r9, %r11           # r11 = A base
    
    # n_vec = n & ~3
    movq    %r12, %r10
    andq    $-4, %r10
    
    # If n < 4, go all scalar
    cmpq    $4, %r12
    jl      .Lall_scalar
    
    # Row loop: i from 0 to n-1
    xorl    %esi, %esi          # rsi = i = 0
    
.Lrow_loop:
    # Compute row base: A + 8*i*n
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %rax   # rax = &A[i][0]
    
    # Clear dot product accumulator
    vpxorq  %ymm2, %ymm2, %ymm2
    
    # Load y_2[i] and broadcast
    vmovsd  (%rbx, %rsi, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    # Vector inner loop if n_vec > 0
    xorl    %edi, %edi          # rdi = j = 0
    
    cmpq    $0, %r10
    je      .Lscalar_tail
    
.Lvec_inner:
    # j < n_vec
    # Load A[i][j..j+3] from rax + 8*rdi
    vmovupd (%rax, %rdi, 8), %ymm4
    # Load y_1[j..j+3]
    vmovupd (%r15, %rdi, 8), %ymm5
    
    # For x1: ymm2 += A * y_1
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    
    # For x2: x2[j..j+3] += A * y_2[i]
    # Need A again, so reload
    vmovupd (%rax, %rdi, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r14, %rdi, 8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14, %rdi, 8)
    
    addl    $4, %edi
    cmpq    %r10, %rdi
    jl      .Lvec_inner
    
.Lscalar_tail:
    # Reduce ymm2 to scalar in xmm0
    vextractf128 $0, %ymm2, %xmm0
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has two doubles: [sum_low, sum_high]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [high, high]
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = low + high
    
    # Scalar tail: j from n_vec to n-1
    movq    %r10, %rcx          # rcx = j (element index)
    cmpq    %r12, %r10
    je      .Lfinish_row
    
.Lscalar_tail_inner:
    # A[i][j] at rax + 8*rcx
    movsd   (%rax, %rcx, 8), %xmm4
    
    # y_1[j]
    movsd   (%r15, %rcx, 8), %xmm5
    
    # dot += A[i][j] * y_1[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    # x2[j] += A[i][j] * y_2[i]
    movsd   (%rax, %rcx, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r14, %rcx, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r14, %rcx, 8)
    
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lscalar_tail_inner
    
.Lfinish_row:
    # x1[i] += xmm0
    vmovsd  (%r13, %rsi, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13, %rsi, 8)
    
    # Next row
    addl    $1, %esi
    cmpq    %r12, %rsi
    jl      .Lrow_loop
    
    vzeroupper
    ret

.Lall_scalar:
    # n < 4, all scalar
    xorl    %esi, %esi
.Lall_scalar_row:
    xorps   %xmm0, %xmm0
    movsd   (%rbx, %rsi, 8), %xmm3
    
    xorl    %edi, %edi
.Lall_scalar_inner:
    # A[i][j] at r11 + 8*(i*n + j)
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %rax
    leaq    (%rax, %rdi, 8), %rax
    
    movsd   (%rax), %xmm4
    movsd   (%r15, %rdi, 8), %xmm5
    
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    movsd   (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r14, %rdi, 8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r14, %rdi, 8)
    
    addl    $1, %edi
    cmpq    %r12, %rdi
    jl      .Lall_scalar_inner
    
    vmovsd  (%r13, %rsi, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13, %rsi, 8)
    
    addl    $1, %esi
    cmpq    %r12, %rsi
    jl      .Lall_scalar_row
    
    vzeroupper
    ret
