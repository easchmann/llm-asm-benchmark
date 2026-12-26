    .text
    .globl syrk
    .type syrk, @function
syrk:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Arguments
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = m
    # rdx = C
    # rcx = A

    vmovsd  %xmm0, -8(%rbp)  # Save Alpha
    vmovsd  %xmm1, -16(%rbp) # Save Beta

    vzeroupper

    # Broadcast Alpha and Beta
    vbroadcastsd -8(%rbp), %ymm0   # ymm0 = Alpha
    vbroadcastsd -16(%rbp), %ymm1  # ymm1 = Beta

    vmovsd  -8(%rbp),  %xmm15      # Scalar Alpha in %xmm15
    vmovsd  -16(%rbp), %xmm14      # Scalar Beta in %xmm14

    movq    $0, %r14             # i = 0

.loop_i:
    cmpq    %r12, %r14
    jge     .done

    # Calculate A Row Addresses
    movq    %r14, %r8
    imulq   %r13, %r8
    leaq    (%rcx, %r8, 8), %rax  # rax = A + i*m*8

    # q = n - i
    movq    %r12, %r8
    subq    %r14, %r8             # r8 = n - i

    # RA = i*n + i
    movq    %r14, %r15
    imulq   %r12, %r15
    addq    %r14, %r15           # r15 = C offset (doubles)
    leaq    (%rdx, %r15, 8), %rbx # Save base C ptr in rbx

    # Scale C[i:i, i] = beta * C[i:i, i] (scalar)
    vmulsd  %xmm14, (%rbx), %xmm2
    vmovsd  %xmm2, (%rbx)

    # Scale C[i+1:i+1, i] etc.
    movq    $1, %r15
.scale_loop:
    cmpq    %r15, %r8
    jle     .scale_done
    vmulsd  %xmm14, (%rbx, %r15, 8), %xmm2
    vmovsd  %xmm2, (%rbx, %r15, 8)
    incq    %r15
    jmp     .scale_loop
.scale_done:

    # Inner Sums
    # ymm2 = sum A[i][k] * A[i][k] (scalar)
    # xmm3..xmm7 = sum A[i][k] * A[i+p][k]

    vmovsd  -8(%rbp), %xmm2      # Alpha for diagonal
    vpxor   %ymm8, %ymm8, %ymm8

    # Diagonal accumulation
    vmovsd  .zero_d(%rip), %xmm9
    movq    %r13, %r15
    # Simple scalar loop for diagonal
.diag_loop:
    testq   %r15, %r15
    jz      .diag_done
    vmovsd  (%rax), %xmm10
    vmulsd  %xmm10, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    addq    $8, %rax
    decq    %r15
    jmp     .diag_loop
.diag_done:
    # Note: We must restart rax or handle indices
    # Let's rewind rax
    negq    %r13
    leaq    (%rax, %r13, 8), %rax
    negq    %r13


    # Vector accumulation for off-diagonals
    # We can do 2 qwords at a time using xmm or 4 using ymm

    # Let's do k loop
    # Restore rax to row start of i
    # Load A[i+1][k] etc and multiply with A[i][k]

    # Since we have to do low triangle, i+j <= n

    # Vector loop (4 at a time)
    # We accumulate scalar sums in ymm2, ymm3, ymm4, ymm5

    vmovsd  .zero_d(%rip), %xmm3
    vmovsd  .zero_d(%rip), %xmm4
    vmovsd  .zero_d(%rip), %xmm5
    vmovsd  .zero_d(%rip), %xmm6

    movq    %r13, %r15
    movq    %r13, %r11
    andq    $-4, %r11
    testq   %r11, %r11
    jz      .remainder

.vec_loop:
    vmovupd (%rax), %xmm12
    # A[i][k] in xmm12
    # A[i+1][k]
    leaq    (%rax, %r13, 8), %r10
    vmovupd (%r10), %xmm13
    vmulpd  %xmm12, %xmm13, %xmm13
    vaddpd  %xmm13, %xmm3, %xmm3  # We only need scalar technically
    # But let's just do scalar add later

    addq    $8, %rax
    addq    $8, %rax
    subq    $2, %r11
    jnz     .vec_loop

.remainder:
    # Remaining
    movq    %r13, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .calc_done
    # one left
    vmovsd  (%rax), %xmm12
    vmovsd  (%r10), %xmm13
    vmulsd  %xmm12, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm3, %xmm3

.calc_done:
    # Sum horizontally x3
    # Just use `vaddsd` for now since we have scalar results

    # Store C[i][j]
    vmulsd  %xmm15, %xmm9, %xmm9
    vaddsd  %xmm9, (%rbx), %xmm9
    vmovsd  %xmm9, (%rbx)

    # Cleanup loop
    incq    %r14
    jmp     .loop_i

.done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
.zero_d:
    .double 0.0

    .section .note.GNU-stack,"",@progbits
