    .text
    .globl mvt
    .type mvt, @function
    .align 32

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    movq    %r9,  %rbp      # A

    # --- First Loop: x1[i] = x1[i] + sum_j A[i][j] * y_1[j] ---
    movq    $0, %rdi        # i

L1_outer:
    cmpq    %rbx, %rdi
    jge     L2_init
    
    # Calculate row pointer offset
    movq    %rdi, %rax
    imulq   %rbx, %rax      # i * n
    leaq    (%rbp, %rax, 8), %r10  # ptr to A[i][0]
    
    vxorpd  %ymm0, %ymm0, %ymm0    # acc
    movq    $0, %rcx        # j

L1_inner:
    cmpq    %rbx, %rcx
    jge     L1_scalar
    
    # SIMD loop (unrolled 4x using ymm)
    leaq    -3(%rbx), %rdx
    cmpq    %rdx, %rcx
    jge     L1_scalar
    
    # Load 4 doubles of A[i][j] and y_1[j]
    vmovupd (%r10, %rcx, 8), %ymm1
    vmovupd (%r14, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    
    vmovupd 32(%r10, %rcx, 8), %ymm4
    vmovupd 32(%r14, %rcx, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm0, %ymm6, %ymm0
    
    vmovupd 64(%r10, %rcx, 8), %ymm7
    vmovupd 64(%r14, %rcx, 8), %ymm8
    vmulpd  %ymm7, %ymm8, %ymm9
    vaddpd  %ymm0, %ymm9, %ymm0
    
    vmovupd 96(%r10, %rcx, 8), %ymm10
    vmovupd 96(%r14, %rcx, 8), %ymm11
    vmulpd  %ymm10, %ymm11, %ymm12
    vaddpd  %ymm0, %ymm12, %ymm0
    
    addq    $16, %rcx
    jmp     L1_inner_scalar_check

L1_inner_scalar:
    # Jump here if remaining < 16
    cmpq    %rbx, %rcx
    jge     L1_scalar

L1_tail:
    vmovsd  (%r10, %rcx, 8), %xmm1
    vmulsd  (%r14, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    addq    $1, %rcx
    cmpq    %rbx, %rcx
    jl      L1_tail
    jmp     L1_scalar

L1_inner_scalar_check:
    # Check if we have at least 16 more
    leaq    -16(%rbx), %rdx
    cmpq    %rdx, %rcx
    jle     L1_inner
    # Fall through to scalar tail

L1_scalar:
    # Horizontal add ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm2
    vunpckhpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    
    vaddsd  (%r12, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rdi, 8)
    
    addq    $1, %rdi
    jmp     L1_outer

L2_init:
    # --- Second Loop: x2[i] = x2[i] + sum_j A[j][i] * y_2[j] ---
    # This is a column access pattern: A[j][i] = A[j*n + i]
    # This is slow due to cache misses, but straightforward.
    # We iterate i (outer), then j (inner).
    
    movq    $0, %rdi        # i (index for x2)

L2_outer:
    cmpq    %rbx, %rdi
    jge     L2_done
    
    vpxor   %ymm0, %ymm0, %ymm0    # acc
    movq    $0, %rcx        # j

L2_inner:
    cmpq    %rbx, %rcx
    jge     L2_store
    
    # A[j][i] address:
    movq    %rcx, %rax
    imulq   %rbx, %rax      # j * n
    addq    %rdi, %rax      # j*n + i
    
    vmovsd  (%rbp, %rax, 8), %xmm1
    vmulsd  (%r15, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    addq    $1, %rcx
    jmp     L2_inner

L2_store:
    vaddsd  (%r13, %rdi, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rdi, 8)
    
    addq    $1, %rdi
    jmp     L2_outer

L2_done:
    vzeroupper
    
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
