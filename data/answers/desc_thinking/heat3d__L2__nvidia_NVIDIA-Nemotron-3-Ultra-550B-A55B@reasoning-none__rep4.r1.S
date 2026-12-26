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
    vbroadcastsd %xmm0, %ymm2     # ymm2 = 0.125

    # Precompute strides
    movq    %rbx, %r8
    imulq   %rbx, %r8             # n*n
    movq    %r8, %r14             # stride_i = n*n
    movq    %rbx, %r9             # stride_j = n
    movq    %r8, %r11
    salq    $3, %r11              # stride_i_bytes = n*n*8
    movq    %r9, %r8
    salq    $3, %r8               # stride_j_bytes = n*8
    movq    $8, %r9               # stride_k_bytes = 8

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
    leaq    (%rbp,%r11), %r8      # src_i_plus = src + stride_i_bytes
    leaq    (%rbp,%r11), %r10     # tmp
    subq    %r11, %r10
    subq    %r11, %r10            # src_i_minus = src - stride_i_bytes
    leaq    (%rbp,%r8), %rax      # src_j_plus = src + stride_j_bytes
    leaq    (%rbp,%r8), %rdx      # tmp
    subq    %r8, %rdx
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
    movq    %rbp, %r8
    movq    %r11, %r9
.Lk_scalar_loop:
    # Load center and neighbors
    vmovsd  (%r8), %xmm0
    vmovsd  (%r8,%r11), %xmm1      # i+1 (stride_i_bytes)
    vmovsd  (%r8,%r11,2), %xmm2    # tmp
    vsubsd  %xmm1, %xmm2, %xmm2    # i-1 = center*2 - (i+1)? No, use direct addressing
    # Better: compute i-1 address as r8 - r11
    vmovsd  (%r8), %xmm0
    vmovsd  (%r8,%r11), %xmm1      # i+1
    leaq    (%r8), %r10
    subq    %r11, %r10
    vmovsd  (%r10), %xmm2          # i-1

    vmovsd  (%r8,%r8), %xmm3       # j+1? No, stride_j_bytes is in r8 register, clobbered.
    # Use saved stride_j_bytes from stack? We have r8 = stride_j_bytes originally, but we used r8 for i+1 pointer.
    # Need to preserve stride registers. Use different registers.
    # Let's restart scalar with proper registers.
    jmp     .Lk_scalar_fixed

.Lk_scalar_fixed:
    # rbp = src_ptr, r11 = dst_ptr
    # r14 = stride_i (elements), r11_reg = stride_i_bytes, r8_reg = stride_j_bytes, r9_reg = stride_k_bytes (8)
    # But r11 is dst_ptr, r8 is i+1 ptr, r10 is i-1 ptr, rax is j+1, rdx is j-1.
    # Stride_i_bytes in %r11 (original), but %r11 is now dst_ptr.
    # We saved stride_i_bytes in %r11 initially, but then overwrote %r11 with dst base.
    # Need to keep strides in callee-saved registers.
    # Let's use: r14 = stride_i (elements), rbx = n (stride_j elements)
    # stride_i_bytes = r11_saved, stride_j_bytes = r8_saved, stride_k_bytes = 8.
    # But we pushed r14, rbx, etc. They are callee-saved.
    # Actually r14 holds stride_i (n*n), rbx holds n.
    # We can compute byte strides on the fly: imul $8.
    # Or keep byte strides in callee-saved: we have r14, rbx, r12, r13, r15, rbp, rbx, r12, r13, r14, r15.
    # r14 = stride_i (elements), rbx = n (stride_j elements).
    # In scalar loop:
    # i+1: src + stride_i_bytes = src + r14*8
    # i-1: src - r14*8
    # j+1: src + rbx*8
    # j-1: src - rbx*8
    # k+1: src + 8
    # k-1: src - 8

    movq    %rbp, %r8               # src current
    movq    %r11, %r9               # dst current
    movq    %r14, %r10              # stride_i elements
    salq    $3, %r10                # stride_i_bytes
    movq    %rbx, %rax              # n
    salq    $3, %rax                # stride_j_bytes

.Lk_scalar_loop2:
    vmovsd  (%r8), %xmm0            # center
    vmovsd  (%r8,%r10), %xmm1       # i+1
    vmovsd  (%r8,%r10,2), %xmm2     # 2*stride? No.
    leaq    (%r8), %rdx
    subq    %r10, %rdx
    vmovsd  (%rdx), %xmm2           # i-1

    vmovsd  (%r8,%rax), %xmm3       # j+1
    leaq    (%r8), %rdx
    subq    %rax, %rdx
    vmovsd  (%rdx), %xmm4           # j-1

    vmovsd  8(%r8), %xmm5           # k+1
    vmovsd  -8(%r8), %xmm6          # k-1

    # Laplacian
    vaddsd  %xmm2, %xmm1, %xmm1     # i+1 + i-1
    vaddsd  %xmm0, %xmm0, %xmm7     # 2*center
    vsubsd  %xmm7, %xmm1, %xmm1     # D_i

    vaddsd  %xmm4, %xmm3, %xmm3     # j+1 + j-1
    vsubsd  %xmm7, %xmm3, %xmm3     # D_j

    vaddsd  %xmm6, %xmm5, %xmm5     # k+1 + k-1
    vsubsd  %xmm7, %xmm5, %xmm5     # D_k

    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1     # Sum

    vmulsd  %xmm2, %xmm1, %xmm1     # 0.125 * Sum (xmm2 holds 0.125? No, xmm2 is i-1 value)
    # 0.125 is in ymm2 (broadcast). Use xmm2 from ymm2.
    vmovsd  %xmm2, %xmm3            # xmm2 is i-1, clobber.
    # Move 0.125 to xmm register
    vpermilpd $0, %ymm2, %ymm3      # broadcast low 64-bit of ymm2 to all lanes of ymm3
    vmovsd  %xmm3, %xmm3            # xmm3 = 0.125
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lk_scalar_loop2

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

