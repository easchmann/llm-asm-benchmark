.section .text
.global gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # C (base address)

    # Compute strides in bytes
    leaq    (%r14,%r14,4), %r10   # r10 = nk * 5
    leaq    (%r10,%r14,3), %r10   # r10 = nk * 8  (stride_A)
    leaq    (%r13,%r13,4), %r11   # r11 = nj * 5
    leaq    (%r11,%r13,3), %r11   # r11 = nj * 8  (stride_BC)

    # Initialize row pointers
    movq    %r8, %rax         # A_row = A
    movq    %r15, %rdx        # C_row = C

    # Compute vector loop limit: nj - 4
    movq    %r13, %r8
    subq    $4, %r8           # r8 = nj - 4 (may be negative if nj < 4)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0    # vAlpha
    vbroadcastsd  %xmm1, %ymm1    # vBeta

    # Zero outer loop counter i
    xorq    %rbx, %rbx

i_loop:
    cmpq    %r12, %rbx
    jge     i_end

    # Skip vector loop if nj < 4
    cmpq    $4, %r13
    jl      skip_vector_loop

    # Vector loop over j (blocks of 4)
    xorq    %rbp, %rbp        # j = 0

j_loop_vec:
    cmpq    %r8, %rbp
    jg      j_end_vec

    # Inner k-loop: accumulate dot product for 4 columns
    movq    %r9, %rsi         # B_row = base B
    movq    %rax, %rdi        # A_ptr = A_row
    xorq    %rcx, %rcx        # k = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # vAcc = 0

k_loop_vec:
    cmpq    %r14, %rcx
    jge     k_end_vec

    # Load A[i,k] and broadcast to YMM4
    vmovsd  (%rdi), %xmm4
    vbroadcastsd  %xmm4, %ymm4

    # Load B[k, j:j+4] (unaligned)
    vmovupd (%rsi,%rbp,8), %ymm3

    # FMA: vAcc += vA * vB
    vfmadd231pd   %ymm4, %ymm3, %ymm2

    # Advance pointers
    addq    $8, %rdi
    addq    %r11, %rsi
    incq    %rcx
    jmp     k_loop_vec

k_end_vec:
    # Scale accumulator by alpha
    vmulpd  %ymm0, %ymm2, %ymm2

    # Compute C pointer: C_row + j*8
    leaq    (%rdx,%rbp,8), %rcx

    # Load current C values
    vmovupd (%rcx), %ymm5

    # Fused update: C = C*beta + alpha*A*B
    vfmadd231pd   %ymm1, %ymm2, %ymm5

    # Store back
    vmovupd %ymm5, (%rcx)

    # Next block of 4 columns
    addq    $4, %rbp
    jmp     j_loop_vec

j_end_vec:

skip_vector_loop:
    # Remainder loop for remaining columns (1-3)
    # rbp already holds current j (multiple of 4, or 0 if vector loop skipped)

j_loop_rem:
    cmpq    %r13, %rbp
    jge     j_end_rem

    # Scalar accumulation for one column j
    vxorpd  %xmm2, %xmm2, %xmm2   # acc = 0
    movq    %r9, %rsi             # B_row = base B
    movq    %rax, %rdi            # A_ptr = A_row
    xorq    %rcx, %rcx            # k = 0

k_loop_rem:
    cmpq    %r14, %rcx
    jge     k_end_rem

    # Load A[i,k]
    vmovsd  (%rdi), %xmm4
    # Load B[k,j]
    vmovsd  (%rsi,%rbp,8), %xmm3
    # Multiply and accumulate
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Advance pointers
    addq    $8, %rdi
    addq    %r11, %rsi
    incq    %rcx
    jmp     k_loop_rem

k_end_rem:
    # Scale by alpha
    vmulsd  %xmm0, %xmm2, %xmm2

    # C pointer
    leaq    (%rdx,%rbp,8), %rcx

    # Load C[i,j], compute beta*C + alpha*A*B
    vmovsd  (%rcx), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5

    # Store
    vmovsd  %xmm5, (%rcx)

    # Next column
    incq    %rbp
    jmp     j_loop_rem

j_end_rem:

    # Advance to next row
    addq    %r10, %rax        # A_row += stride_A
    addq    %r11, %rdx        # C_row += stride_BC
    incq    %rbx              # i++
    jmp     i_loop

i_end:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
