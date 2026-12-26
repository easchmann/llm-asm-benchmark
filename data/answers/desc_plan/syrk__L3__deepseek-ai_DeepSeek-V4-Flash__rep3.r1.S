    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    # Save n, m, C, A
    movq    %rdi, %rbx           # rbx = n
    movq    %rsi, %rbp           # rbp = m
    movq    %rdx, %r14           # r14 = C base
    movq    %rcx, %r15           # r15 = A base

    # Save alpha and beta in registers
    vmovapd %xmm0, %xmm12        # xmm12 = alpha
    vmovapd %xmm1, %xmm13        # xmm13 = beta

    # i loop: for i = 0 to n-1
    xorq    %r12, %r12           # r12 = i = 0

.outer_loop:
    cmpq    %rbx, %r12
    jge     .done

    # Compute A row i pointer: A + i*m*8
    movq    %r12, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %r13   # r13 = &A[i][0]

    # j loop: for j = 0 to i (inclusive)
    xorq    %r11, %r11           # r11 = j = 0

.middle_loop:
    cmpq    %r12, %r11
    jg      .next_i

    # Compute A row j pointer: A + j*m*8
    movq    %r11, %rax
    imulq   %rbp, %rax
    leaq    (%r15,%rax,8), %r8    # r8 = &A[j][0]

    # Compute C[i][j] address: C + (i*n + j)*8
    movq    %r12, %rax           # rax = i
    imulq   %rbx, %rax           # rax = i*n
    addq    %r11, %rax           # rax = i*n + j
    leaq    (%r14,%rax,8), %r9   # r9 = &C[i][j]

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator = 0

    # Vector loop: process 4 doubles at a time
    movq    %rbp, %rax
    andq    $-4, %rax            # rax = m & ~3 (largest multiple of 4)
    xorq    %rcx, %rcx           # rcx = k = 0
    testq   %rax, %rax
    jz      .skip_vector

.vector_loop:
    vmovupd (%r13,%rcx,8), %ymm1 # ymm1 = A[i][k..k+3]
    vmovupd (%r8,%rcx,8), %ymm2  # ymm2 = A[j][k..k+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0  # ymm0 += ymm1 * ymm2
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .vector_loop

.skip_vector:
    # Horizontal sum of ymm0 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1 # high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0   # low + high
    vpermilpd $1, %xmm0, %xmm1    # swap low/high
    vaddsd  %xmm1, %xmm0, %xmm0   # sum all 4

    # Handle remainder: m % 4 elements after vector loop
    movq    %rbp, %rax
    andq    $3, %rax              # rax = m % 4
    # rcx currently = vec_end (multiple of 4). Need to process from vec_end to m-1.
    # We compare k (rcx) to m (rbp)

.remainder_loop:
    cmpq    %rbp, %rcx            # if k >= m, done
    jge     .remainder_done

    movsd   (%r13,%rcx,8), %xmm1  # xmm1 = A[i][k]
    movsd   (%r8,%rcx,8), %xmm2   # xmm2 = A[j][k]
    mulsd   %xmm2, %xmm1          # xmm1 = A[i][k] * A[j][k]
    vaddsd  %xmm1, %xmm0, %xmm0   # accumulate
    incq    %rcx
    jmp     .remainder_loop

.remainder_done:
    # xmm0 = total dot product
    # Multiply by alpha
    vmulsd  %xmm12, %xmm0, %xmm0  # xmm0 = alpha * dot

    # Load C[i][j]
    movsd   (%r9), %xmm2          # xmm2 = C[i][j]
    # Multiply by beta
    vmulsd  %xmm13, %xmm2, %xmm2  # xmm2 = beta * C[i][j]

    # result = alpha*dot + beta*C[i][j]
    vaddsd  %xmm2, %xmm0, %xmm0

    # Store back to C[i][j]
    movsd   %xmm0, (%r9)

    # Increment j
    incq    %r11
    jmp     .middle_loop

.next_i:
    incq    %r12
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
