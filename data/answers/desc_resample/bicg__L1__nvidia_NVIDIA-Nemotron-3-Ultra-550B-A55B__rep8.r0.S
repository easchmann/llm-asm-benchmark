.section .text
.globl bicg
.type bicg, @function
bicg:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A (will become current row pointer)
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    # %r9 = p (already in place)
    movq    56(%rsp), %r10      # r (7th argument)

    # Compute vector and remainder counts
    movq    %r12, %r8
    shrq    $2, %r8             # m_vec = m / 4
    movq    %r12, %rbp
    andq    $3, %rbp            # m_rem = m % 4

    # Zero s array
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rcx
    movq    %r15, %rdi
    testq   %rcx, %rcx
    jz      1f
0:  vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     0b
1:  movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      2f
    xorq    %rax, %rax
0:  vmovq   %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     0b
2:

    # Outer loop over rows
    xorq    %r11, %r11          # i = 0
.row_loop:
    cmpq    %r13, %r11
    jge     .row_done

    # Load r[i] and broadcast
    vmovsd  (%r10,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # vector dot product accumulator
    vxorpd  %xmm7, %xmm7, %xmm7     # scalar remainder accumulator

    # Set up current pointers
    movq    %r14, %rdi              # A_cur
    movq    %r9,  %rsi              # p_cur
    movq    %r15, %rdx              # s_cur

    # Vectorized column loop
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      .vec_done
.vec_loop:
    vmovupd (%rdi), %ymm3           # load 4 doubles from A
    vmovupd (%rsi), %ymm4           # load 4 doubles from p
    vmulpd  %ymm3, %ymm4, %ymm5     # A * p
    vaddpd  %ymm5, %ymm2, %ymm2     # accumulate dot product

    vmulpd  %ymm3, %ymm1, %ymm5     # A * r[i]
    vmovupd (%rdx), %ymm6           # load s
    vaddpd  %ymm5, %ymm6, %ymm6     # s += A * r[i]
    vmovupd %ymm6, (%rdx)           # store s

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .vec_loop

.vec_done:
    # Remainder column loop
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .rem_done
.rem_loop:
    vmovsd  (%rdi), %xmm3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7     # remainder dot product

    vmulsd  %xmm3, %xmm1, %xmm5     # A * r[i] (xmm1 holds r[i])
    vmovsd  (%rdx), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx)           # update s

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .rem_loop

.rem_done:
    # Horizontal sum of ymm2 + remainder -> q[i]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r11,8)

    # Advance to next row
    leaq    (%r14,%r12,8), %r14     # A += m * sizeof(double)
    incq    %r11
    jmp     .row_loop

.row_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
