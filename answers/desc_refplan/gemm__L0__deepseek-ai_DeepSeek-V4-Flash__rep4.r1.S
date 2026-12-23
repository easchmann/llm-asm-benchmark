.globl gemm
.type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save original pointers
    movq %rcx, %r13          # C pointer
    movq %r8,  %r12          # A pointer
    movq %r9,  %r14          # B pointer

    # Save sizes
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %rbx          # nk

    # Vector end
    movq %rsi, %r8
    andq $-4, %r8            # nj & ~3

    vbroadcastsd %xmm1, %ymm5   # beta

    # Strides
    imulq $8, %rsi, %rcx     # stride_C = nj*8
    imulq $8, %rdx, %r9      # stride_A = nk*8
    imulq $8, %rsi, %rdi     # stride_B = nj*8

    movq %r13, %rdx          # C_ptr
    movq %r12, %rax          # A_ptr
    movq %r14, %rsi          # B_ptr

.row_loop:
    testq %r10, %r10
    jz .done

    # Scale C row by beta
    xorq %r13, %r13          # j = 0
    cmpq %r8, %r13
    jge .scale_scalar
.scale_vec:
    vmovupd (%rdx,%r13,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r13,8)
    addq $4, %r13
    cmpq %r8, %r13
    jl .scale_vec
.scale_scalar:
    cmpq %r11, %r13
    jge .k_loop
    vmovsd (%rdx,%r13,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r13,8)
    incq %r13
    cmpq %r11, %r13
    jl .scale_scalar

.k_loop:
    xorq %r12, %r12          # k = 0
    movq %rsi, %rax          # B_row = B_ptr

.k_iter:
    cmpq %rbx, %r12
    jge .next_row

    # s = alpha * A[i][k]
    vmovsd (%rax,%r12,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq %r13, %r13          # j = 0
    cmpq %r8, %r13
    jge .k_scalar

.k_vec:
    vmovupd (%rdx,%r13,8), %ymm3
    vmovupd (%rax,%r13,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r13,8)
    addq $4, %r13
    cmpq %r8, %r13
    jl .k_vec

.k_scalar:
    cmpq %r11, %r13
    jge .next_k
    vmovsd (%rdx,%r13,8), %xmm3
    vmovsd (%rax,%r13,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx,%r13,8)
    incq %r13
    cmpq %r11, %r13
    jl .k_scalar

.next_k:
    incq %r12
    addq %rcx, %rax          # B_row += stride_B (nj*8) — wait, that's wrong!
    # Actually B stride should be nj*8, which was stored in rdi.

    # Fix: use rdi directly.
    addq %rdi, %rax
    jmp .k_iter

.next_row:
    addq %rcx, %rdx          # C += nj*8
    addq %r9, %rax           # A += nk*8  (but B_row was in rax!)
    # Need to restore A_ptr from original

    # Better: keep A_ptr in r9 and B_row in rsi.
    # But we used rsi for B_ptr earlier. Let's redo cleanly.

    # Proper clean version below:

