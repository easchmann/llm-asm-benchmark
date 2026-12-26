.section .text
.balign 32
.globl heat3d
.type heat3d, @function
heat3d:
    .cfi_startproc
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    pushq   %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %rbx        # n
    movq    %rdx, %r12        # A base
    movq    %rcx, %r13        # B base

    # Precompute constants: 0.125 as double
    movq    $0x3fc0000000000000, %rax
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm2     # ymm2 = 0.125 (broadcast to all 4 lanes)

    # Precompute strides
    movq    %rbx, %r8
    imulq   %rbx, %r8             # n*n
    movq    %r8, %r14             # stride_i = n*n (elements)
    movq    %rbx, %r9             # stride_j = n (elements)
    movq    %r8, %r11
    salq    $3, %r11              # stride_i_bytes = n*n*8
    movq    %r9, %r8
    salq    $3, %r8               # stride_j_bytes = n*8
    # stride_k_bytes = 8 (constant)

    # Outer time step loop
    testq   %r15, %r15
    jle     .Lend

.Ltstep_loop:
    decq    %r15
    # swap A and B pointers
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %rsi, %r12
    movq    %rdi, %r13
    # r12 = src (old), r13 = dst (new)

    # i loop: 1 to n-2
    movq    $1, %rdi
.Li_loop:
    cmpq    %rbx, %rdi
    jge     .Li_end
    leaq    -1(%rbx), %rax
    cmpq    %rdi, %rax
    jle     .Li_end

    # j loop: 1 to n-2
    movq    $1, %rsi
.Lj_loop:
    cmpq    %rbx, %rsi
    jge     .Lj_end
    leaq    -1(%rbx), %rax
    cmpq    %rsi, %rax
    jle     .Lj_end

    # k loop vectorized: k = 1 to n-2, step 4
    # Compute base pointers for this (i,j) at k=1
    movq    %rdi, %rax
    imulq   %r14, %rax            # i * n*n
    movq    %rsi, %rdx
    imulq   %rbx, %rdx            # j * n
    addq    %rdx, %rax
    addq    $1, %rax              # k=1
    salq    $3, %rax              # *8
    leaq    (%r12,%rax), %rbp     # src base for k=1
    leaq    (%r13,%rax), %r11     # dst base for k=1

    # Precompute neighbor base pointers
    # r11 holds stride_i_bytes (saved earlier), r8 holds stride_j_bytes
    leaq    (%rbp,%r11), %r8      # src_i_plus = src + stride_i_bytes
    leaq    (%rbp,%r11), %r10     # tmp = src + stride_i_bytes
    subq    %r11, %r10            # tmp = src
    subq    %r11, %r10            # src_i_minus = src - stride_i_bytes
    leaq    (%rbp,%r8), %rax      # src_j_plus = src + stride_j_bytes
    leaq    (%rbp,%r8), %rdx      # tmp = src + stride_j_bytes
    subq    %r8, %rdx             # tmp = src
    subq    %r8, %rdx             # src_j_minus = src - stride_j_bytes

    # k loop iteration count: (n-2) elements, process 4 per iteration
    movq    %rbx, %rcx
    subq    $2, %rcx              # n-2
    shrq    $2, %rcx
    jz      .Lk_scalar

.Lk_vector:
    # Load center (k..k+3)
    vmovupd (%rbp), %ymm3
    # Load i neighbors
    vmovupd (%r8), %ymm4          # i+1
    vmovupd (%r10), %ymm5         # i-1
    # Load j neighbors
    vmovupd (%rax), %ymm6         # j+1
    vmovupd (%rdx), %ymm7         # j-1
    # Load k neighbors (k+1 and k-1)
    vmovupd 32(%rbp), %ymm8       # k+1
    vmovupd -32(%rbp), %ymm9      # k-1

    # Compute Laplacian components
    # D_i = i_plus + i_minus - 2*center
    vaddpd  %ymm5, %ymm4, %ymm4   # i_plus + i_minus
    vaddpd  %ymm3, %ymm3, %ymm5   # 2*center
    vsubpd  %ymm5, %ymm4, %ymm4   # D_i

    # D_j = j_plus + j_minus - 2*center
    vaddpd  %ymm7, %ymm6, %ymm6   # j_plus + j_minus
    vsubpd  %ymm5, %ymm6, %ymm6   # D_j

    # D_k = k_plus + k_minus - 2*center
    vaddpd  %ymm9, %ymm8, %ymm8   # k_plus + k_minus
    vsubpd  %ymm5, %ymm8, %ymm8   # D_k

    # Sum = D_i + D_j + D_k
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm8, %ymm4, %ymm4

    # Update: dst = center + 0.125 * Sum
    vmulpd  %ymm2, %ymm4, %ymm4   # 0.125 * Sum
    vaddpd  %ymm3, %ymm4, %ymm4   # center + ...
    vmovupd %ymm4, (%r11)         # store

    # Advance pointers by 4*8 = 32 bytes
    addq    $32, %rbp
    addq    $32, %r8
    addq    $32, %r10
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %r11

    decq    %rcx
    jnz     .Lk_vector

    # Scalar remainder for k (0-3 elements)
    movq    %rbx, %rcx
    subq    $2, %rcx              # n-2
    andq    $3, %rcx
    jz      .Lk_done

.Lk_scalar:
    # Strides: r14 = stride_i (elements), rbx = stride_j (elements)
    # Compute byte strides
    movq    %r14, %r8
    salq    $3, %r8               # stride_i_bytes
    movq    %rbx, %r9
    salq    $3, %r9               # stride_j_bytes
    # stride_k_bytes = 8

    movq    %rbp, %r10            # src current
    movq    %r11, %rax            # dst current

.Lk_scalar_loop:
    vmovsd  (%r10), %xmm0         # center
    vmovsd  (%r10,%r8), %xmm1     # i+1
    leaq    (%r10), %rdx
    subq    %r8, %rdx
    vmovsd  (%rdx), %xmm2         # i-1

    vmovsd  (%r10,%r9), %xmm3     # j+1
    leaq    (%r10), %rdx
    subq    %r9, %rdx
    vmovsd  (%rdx), %xmm4         # j-1

    vmovsd  8(%r10), %xmm5        # k+1
    vmovsd  -8(%r10), %xmm6       # k-1

    # Laplacian
    vaddsd  %xmm2, %xmm1, %xmm1   # i+1 + i-1
    vaddsd  %xmm0, %xmm0, %xmm7   # 2*center
    vsubsd  %xmm7, %xmm1, %xmm1   # D_i

    vaddsd  %xmm4, %xmm3, %xmm3   # j+1 + j-1
    vsubsd  %xmm7, %xmm3, %xmm3   # D_j

    vaddsd  %xmm6, %xmm5, %xmm5   # k+1 + k-1
    vsubsd  %xmm7, %xmm5, %xmm5   # D_k

    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1   # Sum

    # 0.125 is in ymm2 (all lanes). Extract to xmm
    vmovsd  %xmm2, %xmm7          # xmm2 holds lane 0 of ymm2 = 0.125
    vmulsd  %xmm7, %xmm1, %xmm1   # 0.125 * Sum
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    addq    $8, %r10
    addq    $8, %rax
    decq    %rcx
    jnz     .Lk_scalar_loop

.Lk_done:
    incq    %rsi
    jmp     .Lj_loop

.Lj_end:
    incq    %rdi
    jmp     .Li_loop

.Li_end:
    testq   %r15, %r15
    jg      .Ltstep_loop

.Lend:
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbx
    .cfi_def_cfa_offset 16
    popq    %rbp
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size heat3d, .-heat3d
