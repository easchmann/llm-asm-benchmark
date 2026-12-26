.section .text
.globl gemm
.type gemm, @function
gemm:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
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

    # Move integer arguments to callee-saved registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=C, R8=A, R9=B
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # C (base pointer)
    # r8 = A (base), r9 = B (base) already in place

    # Save alpha, beta in XMM registers
    vmovapd %xmm0, %xmm2      # alpha (scalar)
    vmovapd %xmm1, %xmm3      # beta (scalar)
    vbroadcastsd %xmm3, %ymm1 # broadcast beta to YMM1 (for vector scaling)

    # Initialize row pointers
    movq    %r15, %rdi        # row_C = C
    movq    %r8,  %rsi        # row_A = A
    xorq    %rbx, %rbx        # i = 0

.loop_i:
    # Scale row i of C by beta
    xorq    %r10, %r10        # j = 0
.scale_loop:
    cmpq    %r13, %r10
    jge     .scale_done
    leaq    4(%r10), %rax
    cmpq    %r13, %rax
    jg      .scale_scalar     # jump if fewer than 4 elements remain (j+4 > nj)
    # Vectorized: 4 doubles
    vmovupd (%rdi,%r10,8), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r10,8)
    addq    $4, %r10
    jmp     .scale_loop
.scale_scalar:
    vmovsd  (%rdi,%r10,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0   # use xmm3 (beta) for scalar
    vmovsd  %xmm0, (%rdi,%r10,8)
    incq    %r10
    jmp     .scale_loop
.scale_done:

    # Loop over k
    movq    %rsi, %r11        # ptr_A = row_A
    movq    %r9,  %rdx        # ptr_B_row = B (base)
    xorq    %rcx, %rcx        # k = 0
.loop_k:
    cmpq    %r14, %rcx
    jge     .loop_k_done
    # Load A[i*nk + k] and compute alpha * A_ik
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0      # xmm0 = alpha * A_ik
    vbroadcastsd %xmm0, %ymm2        # broadcast to YMM2

    # Inner loop over j
    xorq    %r10, %r10        # j = 0
.loop_j:
    cmpq    %r13, %r10
    jge     .loop_j_done
    leaq    4(%r10), %rax
    cmpq    %r13, %rax
    jg      .loop_j_scalar    # jump if fewer than 4 elements remain (j+4 > nj)
    # Vectorized: 4 doubles
    vmovupd (%rdx,%r10,8), %ymm3   # B[k*nj + j]
    vmovupd (%rdi,%r10,8), %ymm4   # C[i*nj + j]
    vmulpd  %ymm2, %ymm3, %ymm5    # alpha*A_ik * B_kj
    vaddpd  %ymm5, %ymm4, %ymm4    # C += ...
    vmovupd %ymm4, (%rdi,%r10,8)
    addq    $4, %r10
    jmp     .loop_j
.loop_j_scalar:
    vmovsd  (%rdx,%r10,8), %xmm5   # use xmm5 for B (preserve xmm3=beta)
    vmovsd  (%rdi,%r10,8), %xmm6   # use xmm6 for C
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdi,%r10,8)
    incq    %r10
    jmp     .loop_j
.loop_j_done:

    # Next k
    addq    $8, %r11                  # ptr_A += 8
    leaq    (%rdx,%r13,8), %rdx       # ptr_B_row += nj * 8
    incq    %rcx
    jmp     .loop_k
.loop_k_done:

    # Next i
    leaq    (%rdi,%r13,8), %rdi       # row_C += nj * 8
    leaq    (%rsi,%r14,8), %rsi       # row_A += nk * 8
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .loop_i

    # Clean up upper YMM state (good practice before returning)
    vzeroupper

    # Restore callee-saved registers and return
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size gemm, .-gemm
