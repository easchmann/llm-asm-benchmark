.section .rodata
.align 8
const_six: .double 6.0
const_one_eighth: .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %rbx          # tsteps
    movq %rsi, %r11          # n (keep in caller-saved r11)
    movq %rdx, %r13          # A base
    movq %rcx, %r14          # B base

    # Compute stride_j_bytes = n * 8
    movq %r11, %rax
    shlq $3, %rax
    movq %rax, %r12          # r12 = stride_j_bytes

    # Compute stride_i_bytes = n * n * 8
    movq %r12, %rax
    imulq %r11, %rax         # n * (n*8) = n*n*8
    movq %rax, %r15          # r15 = stride_i_bytes

    # Loop over tsteps
    testq %rbx, %rbx
    jle .L_end_tsteps

.L_tsteps_loop:
    # First half-step: src = A, dst = B
    movq %r13, %rdi
    movq %r14, %rsi
    call stencil_update

    # Second half-step: src = B, dst = A
    movq %r14, %rdi
    movq %r13, %rsi
    call stencil_update

    decq %rbx
    jne .L_tsteps_loop

.L_end_tsteps:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

# ------------------------------------------------------------
# void stencil_update(double *src, double *dst, long stride_j_bytes, long stride_i_bytes)
# Updates interior points: dst = src + 0.125 * (6-neighbor Laplacian of src)
# Uses AVX2 (256-bit) for vectorization along k (fastest index).
# ------------------------------------------------------------
.type stencil_update, @function
stencil_update:
    # Save callee-saved registers we will use for temporaries
    pushq %r13
    pushq %r14
    subq $16, %rsp            # keep 16-byte alignment, reserve space for max_offset

    # Load constants into vector registers
    vbroadcastsd const_six(%rip), %ymm10
    vbroadcastsd const_one_eighth(%rip), %ymm11

    # Compute n_minus_2 = (stride_j_bytes / 8) - 2
    movq %r12, %rax
    shrq $3, %rax
    subq $2, %rax
    movq %rax, %r10           # r10 = n_minus_2

    # Precompute max_offset = n_minus_2 * 8 and store on stack
    movq %rax, %r14
    shlq $3, %r14
    movq %r14, 8(%rsp)        # 8(%rsp) = max_offset

    # Initialize loop variables
    movq $1, %r8              # i = 1
    movq %r15, %r11           # i_stride_i = stride_i_bytes (i=1)
    movq %r12, %r13
    subq $40, %r13            # r13 = vec_limit = stride_j_bytes - 40

.L_i_loop:
    movq $1, %r9              # j = 1

.L_j_loop:
    # row_center = src_base + i_stride_i + j * stride_j_bytes
    movq %rdi, %rcx
    addq %r11, %rcx
    movq %r9, %rax
    imulq %r12, %rax
    addq %rax, %rcx           # rcx = row_center

    # dst_row = dst_base + i_stride_i + j * stride_j_bytes
    movq %rsi, %rdx
    addq %r11, %rdx
    addq %rax, %rdx           # rdx = dst_row

    # Vectorized k loop (step 4, 32 bytes)
    movq $8, %rax             # offset = 8 (k=1)
    cmpq %r13, %rax
    jg .L_k_scalar            # skip vector loop if no full vectors

.L_k_vec_loop:
    # Load center, left, right
    vmovupd (%rcx,%rax), %ymm0
    vmovupd -8(%rcx,%rax), %ymm1
    vmovupd 8(%rcx,%rax), %ymm2

    # Load down (row_center - stride_j)
    leaq -(%r12), %r14
    addq %rcx, %r14
    vmovupd (%r14,%rax), %ymm3

    # Load up (row_center + stride_j)
    leaq (%r12), %r14
    addq %rcx, %r14
    vmovupd (%r14,%rax), %ymm4

    # Load back (row_center - stride_i)
    leaq -(%r15), %r14
    addq %rcx, %r14
    vmovupd (%r14,%rax), %ymm5

    # Load front (row_center + stride_i)
    leaq (%r15), %r14
    addq %rcx, %r14
    vmovupd (%r14,%rax), %ymm6

    # Compute neighbors sum
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    # Subtract 6*center
    vmovapd %ymm0, %ymm8
    vmulpd %ymm10, %ymm8, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7

    # Multiply by 0.125 and add center
    vmulpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm0

    # Store result
    vmovupd %ymm0, (%rdx,%rax)

    # Next vector
    addq $32, %rax
    cmpq %r13, %rax
    jle .L_k_vec_loop

.L_k_scalar:
    # Scalar remainder loop
    cmpq 8(%rsp), %rax        # compare with max_offset
    jg .L_j_loop_end

.L_k_scalar_loop:
    # Load scalar values
    vmovsd (%rcx,%rax), %xmm0
    vmovsd -8(%rcx,%rax), %xmm1
    vmovsd 8(%rcx,%rax), %xmm2

    # down
    leaq -(%r12), %r14
    addq %rcx, %r14
    vmovsd (%r14,%rax), %xmm3

    # up
    leaq (%r12), %r14
    addq %rcx, %r14
    vmovsd (%r14,%rax), %xmm4

    # back
    leaq -(%r15), %r14
    addq %rcx, %r14
    vmovsd (%r14,%rax), %xmm5

    # front
    leaq (%r15), %r14
    addq %rcx, %r14
    vmovsd (%r14,%rax), %xmm6

    # Scalar computation
    vaddsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm3, %xmm4, %xmm8
    vaddsd %xmm5, %xmm6, %xmm9
    vaddsd %xmm7, %xmm8, %xmm7
    vaddsd %xmm7, %xmm9, %xmm7

    vmulsd %xmm10, %xmm0, %xmm8   # 6*center (low 64 bits of ymm10)
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm11, %xmm7, %xmm7   # *0.125
    vaddsd %xmm0, %xmm7, %xmm0

    # Store
    vmovsd %xmm0, (%rdx,%rax)

    addq $8, %rax
    cmpq 8(%rsp), %rax
    jle .L_k_scalar_loop

.L_j_loop_end:
    incq %r9
    cmpq %r10, %r9
    jle .L_j_loop

    # Next i
    addq %r15, %r11           # i_stride_i += stride_i_bytes
    incq %r8
    cmpq %r10, %r8
    jle .L_i_loop

    # Cleanup
    addq $16, %rsp
    popq %r14
    popq %r13
    ret

.size heat3d, .-heat3d
.size stencil_update, .-stencil_update
