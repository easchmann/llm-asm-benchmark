.section .text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12            # ni
    movq    %rsi, %r13            # nj
    movq    %rdx, %r14            # nk
    movq    %r9,  %rbx            # B_base (preserve for each i iteration)

    # Compute constant strides (bytes)
    leaq    (,%r13,8), %r10       # nj_stride = nj * 8
    leaq    (,%r14,8), %r15       # nk_stride = nk * 8

    # Set up initial row pointers
    movq    %rcx, %rsi            # C_row = C
    movq    %r8,  %rdx            # A_row = A
    xorq    %rdi, %rdi            # i = 0

    # Preserve alpha/beta in XMM registers that survive YMM ops
    vmovsd  %xmm0, %xmm4          # alpha -> xmm4
    vmovsd  %xmm1, %xmm5          # beta  -> xmm5
    vbroadcastsd %xmm5, %ymm2     # ymm2 = broadcast(beta)

.i_loop:
    cmpq    %r12, %rdi
    jge     .end_i_loop

    # ---------------------------------------------------------
    # Scale current row of C by beta
    # ---------------------------------------------------------
    movq    %rsi, %r11            # C_end = C_row
    addq    %r10, %r11            # C_end += nj_stride
    movq    %rsi, %rax            # C_ptr = C_row

.scale_vec_loop:
    leaq    -32(%r11), %rcx       # RCX = C_end - 32 (temporary)
    cmpq    %rcx, %rax
    jg      .scale_scalar_loop
    vmovupd (%rax), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0   # ymm0 *= beta
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    jmp     .scale_vec_loop

.scale_scalar_loop:
    cmpq    %r11, %rax
    jge     .scale_done
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0   # xmm0 *= beta
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    jmp     .scale_scalar_loop

.scale_done:
    # ---------------------------------------------------------
    # Middle loop over k
    # ---------------------------------------------------------
    xorq    %rcx, %rcx            # k = 0
    movq    %rbx, %r8             # B_row = B_base

.k_loop:
    cmpq    %r14, %rcx
    jge     .end_k_loop

    # tmp = alpha * A[i*nk + k]
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmulsd  %xmm4, %xmm3, %xmm3   # xmm3 = alpha * A_ik
    vbroadcastsd %xmm3, %ymm3     # ymm3 = broadcast(tmp)

    # ---------------------------------------------------------
    # Inner loop over j (vector + scalar remainder)
    # ---------------------------------------------------------
    movq    %rsi, %rax            # C_ptr = C_row
    movq    %r8,  %r11            # B_ptr = B_row
    movq    %rsi, %r9             # C_end = C_row
    addq    %r10, %r9             # C_end += nj_stride

.inner_vec_loop:
    leaq    -32(%r9), %r10        # reuse R10 as temporary limit
    cmpq    %r10, %rax
    jg      .inner_scalar_loop
    vmovupd (%r11), %ymm1         # load B
    vmulpd  %ymm3, %ymm1, %ymm1   # ymm1 = tmp * B
    vmovupd (%rax), %ymm0         # load C
    vaddpd  %ymm1, %ymm0, %ymm0   # C += tmp*B
    vmovupd %ymm0, (%rax)         # store C
    addq    $32, %rax
    addq    $32, %r11
    jmp     .inner_vec_loop

.inner_scalar_loop:
    cmpq    %r9, %rax
    jge     .inner_done
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %r11
    jmp     .inner_scalar_loop

.inner_done:
    # Restore nj_stride (R10 was overwritten as limit)
    leaq    (,%r13,8), %r10

    # Next k
    incq    %rcx
    addq    %r10, %r8             # B_row += nj_stride
    jmp     .k_loop

.end_k_loop:
    # ---------------------------------------------------------
    # Next i
    # ---------------------------------------------------------
    incq    %rdi
    addq    %r10, %rsi            # C_row += nj_stride
    addq    %r15, %rdx            # A_row += nk_stride
    jmp     .i_loop

.end_i_loop:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
