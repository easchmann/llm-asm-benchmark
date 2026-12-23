.section .rodata
.align 32
beta_vec:
    .quad 0, 0, 0, 0

.text
.align 32
.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A
    # [RSP + 48] = B  (6 pushes * 8 = 48, return addr 8 -> 56, but args start at 48(%rsp) relative to entry? 
    # At function entry, RSP points to return address.
    # After 6 pushes, RSP = original_RSP - 48.
    # 7th arg (B) is at original_RSP + 48 = (RSP + 48) + 48 = RSP + 96? No.
    # Standard: Arg 7 is at 8(%rsp) at entry. After pushing 6 regs (48 bytes), it is at 48+8=56(%rsp).
    # Let's verify: push rbx, rbp, r12, r13, r14, r15 (6 regs). Stack aligned to 16? Entry RSP % 16 = 8. 6*8=48. 8+48=56 % 16 = 8. OK.
    # Arg 7 (B) was at 8(%rsp) at entry. Now at 56(%rsp).
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %r8, %r12           # r12 = C
    movq    %r9, %rbx           # rbx = A
    movq    56(%rsp), %rbp      # rbp = B (7th argument)

    # Broadcast alpha to ymm0 (all 4 lanes)
    vbroadcastsd  %xmm0, %ymm0

    # Broadcast beta to ymm1
    vbroadcastsd  %xmm1, %ymm1

    # Outer loop over i (rows of C and A)
    xorq    %rax, %rax          # i = 0
.loop_i:
    cmpq    %r13, %rax
    jge     .end_i

    # Compute base pointers for current row i
    # C_row = C + i * nj * 8
    # A_row = A + i * nk * 8
    movq    %rax, %rdi
    imulq   %r14, %rdi          # rdi = i * nj
    leaq    (%r12,%rdi,8), %rdi # rdi = C_row

    movq    %rax, %rsi
    imulq   %r15, %rsi          # rsi = i * nk
    leaq    (%rbx,%rsi,8), %rsi # rsi = A_row

    # Scale C_row by beta
    movq    %r14, %rcx          # rcx = nj
    shrq    $2, %rcx            # rcx = nj / 4 (vector iterations)
    jz      .beta_remainder
.beta_loop:
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .beta_loop
.beta_remainder:
    movq    %r14, %rcx
    andq    $3, %rcx            # rcx = nj % 4
    jz      .beta_done
.beta_scalar_loop:
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .beta_scalar_loop
.beta_done:

    # Restore C_row pointer for k-loop
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    (%r12,%rdi,8), %rdi # rdi = C_row

    # Loop over k
    xorq    %rdx, %rdx          # k = 0
.loop_k:
    cmpq    %r15, %rdx
    jge     .end_k

    # Load A[i][k] and broadcast to ymm2
    vmovsd  (%rsi,%rdx,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2

    # Compute B_row = B + k * nj * 8
    movq    %rdx, %r8
    imulq   %r14, %r8           # r8 = k * nj
    leaq    (%rbp,%r8,8), %r8   # r8 = B_row

    # Inner loop over j (vectorized by 4)
    movq    %r14, %rcx
    shrq    $2, %rcx            # rcx = nj / 4
    jz      .k_remainder
.k_vector_loop:
    vmovupd (%r8), %ymm3        # Load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3 # A_ik * B_kj
    vmulpd  %ymm0, %ymm3, %ymm3 # alpha * ...
    vaddpd  (%rdi), %ymm3, %ymm3 # + C[i][j..j+3]
    vmovupd %ymm3, (%rdi)       # Store
    addq    $32, %r8
    addq    $32, %rdi
    decq    %rcx
    jnz     .k_vector_loop
.k_remainder:
    movq    %r14, %rcx
    andq    $3, %rcx            # rcx = nj % 4
    jz      .k_done
.k_scalar_loop:
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%rdi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %r8
    addq    $8, %rdi
    decq    %rcx
    jnz     .k_scalar_loop
.k_done:

    # Restore C_row pointer for next k iteration
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    (%r12,%rdi,8), %rdi

    incq    %rdx
    jmp     .loop_k
.end_k:

    incq    %rax
    jmp     .loop_i
.end_i:

    # Clean up
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
