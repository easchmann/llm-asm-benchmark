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

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r14        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %rbp        # p
    movq    56(%rsp), %r11    # r (7th argument on stack)

    # Compute m*8 (byte stride per row)
    movq    %rbx, %r8
    shlq    $3, %r8           # r8 = m*8

    # Zero s array (size m) using vector stores
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9          # j = 0
    movq    %rbx, %rax
    shrq    $2, %rax          # rax = m/4
    testq   %rax, %rax
    jz      2f
1:
    vmovupd %ymm0, (%r14,%r9,8)
    addq    $4, %r9
    decq    %rax
    jnz     1b
2:
    movq    %rbx, %rax
    andq    $3, %rax          # remainder m%4
    testq   %rax, %rax
    jz      3f
3b:
    movq    $0, (%r14,%r9,8)
    incq    %r9
    decq    %rax
    jnz     3b

3:
    # Main loop over i (rows)
    xorq    %r10, %r10        # i = 0
    movq    %r13, %rsi        # row_ptr = A

.i_loop:
    cmpq    %r12, %r10
    jge     .done_i_loop

    # Broadcast r[i] to ymm3
    vmovsd  (%r11,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm3

    # Zero q accumulator (vector) and scalar remainder accumulator
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %xmm5, %xmm5, %xmm5

    # Inner loop over j (columns)
    xorq    %r9, %r9          # j = 0
    movq    %rbx, %rax
    shrq    $2, %rax          # rax = m/4
    testq   %rax, %rax
    jz      .inner_scalar

.inner_vec:
    # Load A[i*m + j], p[j], s[j]
    vmovupd (%rsi,%r9,8), %ymm0
    vmovupd (%rbp,%r9,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2

    # s[j] += r[i] * A[i*m + j]
    vfmadd231pd %ymm3, %ymm0, %ymm2
    vmovupd %ymm2, (%r14,%r9,8)

    # q_acc += A[i*m + j] * p[j]
    vfmadd231pd %ymm0, %ymm1, %ymm6

    addq    $4, %r9
    decq    %rax
    jnz     .inner_vec

.inner_scalar:
    movq    %rbx, %rax
    andq    $3, %rax          # remainder m%4
    testq   %rax, %rax
    jz      .horizontal_sum

.inner_scalar_loop:
    vmovsd  (%rsi,%r9,8), %xmm0
    vmovsd  (%rbp,%r9,8), %xmm1
    vmovsd  (%r14,%r9,8), %xmm2

    # s += r[i] * A
    vmulsd  %xmm4, %xmm0, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r9,8)

    # q += A * p
    vmulsd  %xmm0, %xmm1, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    incq    %r9
    decq    %rax
    jnz     .inner_scalar_loop

.horizontal_sum:
    # Horizontal sum of ymm6 (4 doubles) -> xmm6
    vextractf128 $1, %ymm6, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    # Add scalar remainder
    vaddsd  %xmm5, %xmm6, %xmm6
    # Store q[i]
    vmovsd  %xmm6, (%r15,%r10,8)

    # Next row
    incq    %r10
    addq    %r8, %rsi         # row_ptr += m*8
    jmp     .i_loop

.done_i_loop:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
