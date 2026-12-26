    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments (System V x86-64):
    # RDI = n (long)
    # RSI = m (long)
    # XMM0 = alpha (double)
    # XMM1 = beta (double)
    # RDX = C (double*)
    # RCX = A (const double*)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta to XMM registers we'll use
    movapd  %xmm0, %xmm4    # XMM4 = alpha
    movapd  %xmm1, %xmm5    # XMM5 = beta

    # Save n and m to callee-saved registers
    movq    %rdi, %r12      # R12 = n
    movq    %rsi, %r13      # R13 = m
    movq    %rdx, %r14      # R14 = C
    movq    %rcx, %r15      # R15 = A

    xorl    %ebp, %ebp      # RBP = i = 0

.Louter_loop:
    cmpq    %r12, %rbp
    jge     .Ldone

    # Calculate row i pointers:
    # C row i: C + i * n * 8
    # A row i: A + i * m * 8
    movq    %r12, %rax
    imulq   %rbp, %rax
    leaq    (%r14, %rax, 8), %rbx   # RBX = &C[i*n]

    movq    %r13, %rax
    imulq   %rbp, %rax
    leaq    (%r15, %rax, 8), %r10   # R10 = &A[i*m]

    # --- Scale C[i][0..i] by beta ---
    # Count of elements to scale: i + 1
    movq    %rbp, %r11
    incq    %r11                # R11 = i + 1
    leaq    (%rbx), %r12        # Temp pointer for scaling (start of row i)
    # Actually RBX is already &C[i*n], use it directly but we need to not lose it
    movq    %rbx, %rax          # RAX = start of C row i

.Lscale_loop:
    testq   %r11, %r11
    jz      .Lscale_done

    cmpq    $2, %r11
    jl      .Lscale_one

    # Scale 2 elements at a time
    movupd  (%rax), %xmm2
    mulpd   %xmm5, %xmm2        # XMM5 = beta
    movupd  %xmm2, (%rax)
    addq    $16, %rax
    subq    $2, %r11
    jmp     .Lscale_loop

.Lscale_one:
    # Scale 1 element
    movsd   (%rax), %xmm2
    mulsd   %xmm5, %xmm2        # XMM5 = beta
    movsd   %xmm2, (%rax)
    subq    $1, %r11

.Lscale_done:
    # RBX still holds &C[i*n] for the j-loop below

    # --- j-loop: j from 0 to i ---
    # Compute C[i][j] += alpha * dot(A[i], A[j]) for each j
    xorl    %r11d, %r11d        # R11 = j = 0

.Lj_loop:
    cmpq    %rbp, %r11
    jg      .Lnext_i

    # Calculate A row j pointer: A + j * m * 8
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %r9    # R9 = &A[j*m]

    # Dot product of A[i] (R10) and A[j] (R9)
    movq    %r10, %rax          # RAX = ptr to A[i][0]
    movq    %r9,  %rdx          # RDX = ptr to A[j][0]
    movq    %r13, %rcx          # RCX = m (number of k iterations)

    # Initialize accumulators
    xorps   %xmm2, %xmm2        # XMM2 = accumulator (128-bit)

.Lk_loop:
    testq   %rcx, %rcx
    jz      .Lk_done

    cmpq    $2, %rcx
    jl      .Lk_one

    # Process 2 doubles
    movupd  (%rax), %xmm3
    movupd  (%rdx), %xmm6
    mulpd   %xmm6, %xmm3        # XMM3 = A[i][k]*A[j][k], A[i][k+1]*A[j][k+1]
    addpd   %xmm3, %xmm2        # Accumulate
    addq    $16, %rax
    addq    $16, %rdx
    subq    $2, %rcx
    jmp     .Lk_loop

.Lk_one:
    # Process 1 double
    movsd   (%rax), %xmm3
    movsd   (%rdx), %xmm6
    mulsd   %xmm6, %xmm3        # XMM3 low = A[i][k]*A[j][k]
    addsd   %xmm3, %xmm2        # Accumulate low
    subq    $1, %rcx
    jmp     .Lk_loop

.Lk_done:
    # Sum the two halves of XMM2 to get scalar dot product
    # XMM2 = [sum_low, sum_high]
    movhlps %xmm2, %xmm3
    addsd   %xmm3, %xmm2        # XMM2 low = total dot product

    # C[i][j] += alpha * dot_product
    # C[i][j] is at RBX + j*8
    leaq    (%rbx, %r11, 8), %r8   # R8 = &C[i][j]

    movsd   (%r8), %xmm3
    mulsd   %xmm4, %xmm2        # XMM4 = alpha, XMM2 low = dot
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8)

    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbp
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
