    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Arguments (System V x86-64):
    # RDI = n
    # RSI = m
    # XMM0 = alpha
    # XMM1 = beta
    # R8 = C
    # [RSP+8] = A (first stack arg, since there are 5 register args + 1 stack arg)
    # Wait, System V: 6 register args max for integers, then stack.
    # Int/Ptr args: RDI, RSI, RDX, RCX, R8, R9.
    # Float args: XMM0-XMM7.
    # The function signature: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # n (int) -> RDI
    # m (int) -> RSI
    # alpha (double) -> XMM0
    # beta (double) -> XMM1
    # C (ptr) -> RDX
    # A (ptr) -> RCX
    # So A is in RCX, not on stack. My previous analysis was wrong.
    # Let's re-verify.
    # 1. n (long) -> RDI
    # 2. m (long) -> RSI
    # 3. alpha (double) -> XMM0
    # 4. beta (double) -> XMM1
    # 5. C (double*) -> RDX
    # 6. A (const double*) -> RCX
    # Yes, this is standard.

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # R12 = n
    movq    %rsi, %r13          # R13 = m
    movq    %r8,  %r14          # R14 = C
    movq    %rcx, %r15          # R15 = A
    movapd  %xmm0, %xmm6        # XMM6 = alpha (save in XMM6 to preserve XMM0? No, XMM0 is volatile. But let's use XMM6 for alpha and XMM7 for beta to keep them handy)
    movapd  %xmm1, %xmm7        # XMM7 = beta

    xorl    %ebp, %ebp          # RBP = i = 0

.Louter_loop:
    cmpq    %r12, %rbp
    jge     .Ldone

    # Calculate C row pointer: C + i * n
    leaq    (%r14, %rbp, 8), %rbx
    movq    %r12, %rax
    mulq    %rbp, %rax          # RAX = i * n (unsigned multiply, but values are positive and < 2^63)
    shlq    $3, %rax            # RAX = i * n * 8
    addq    %r14, %rbx          # RBX = C + i * n * 8
    # Wait, leaq (%r14, %rbp, 8) is C + i*8. I need C + i*n*8.
    # Let's do:
    movq    %r12, %rax
    imulq   %rbp, %rax
    leaq    (%r14, %rax, 8), %rbx   # RBX = C + i * n

    # Calculate A row i pointer: A + i * m
    movq    %r13, %rax
    imulq   %rbp, %rax
    leaq    (%r15, %rax, 8), %r10   # R10 = A + i * m

    # --- Scale C[i][0..i] by beta ---
    movq    %rbp, %r11
    incq    %r11                # R11 = count = i + 1
    leaq    (%r14, %rax, 8), %rbx  # Re-calculate RBX? RAX is now i*m*8? No, RAX was i*m.
    # RAX holds i*m. We need RBX = C + i*n.
    movq    %r12, %rax
    imulq   %rbp, %rax
    leaq    (%r14, %rax, 8), %rbx   # RBX = C + i * n

.Lscale_loop:
    testq   %r11, %r11
    jz      .Lscale_done

    cmpq    $2, %r11
    jl      .Lscale_one

    movupd  (%rbx), %xmm2
    mulpd   %xmm7, %xmm2        # XMM7 = beta
    movupd  %xmm2, (%rbx)
    addq    $16, %rbx
    subq    $2, %r11
    jmp     .Lscale_loop

.Lscale_one:
    movupd  (%rbx), %xmm2
    mulpd   %xmm7, %xmm2
    movupd  %xmm2, (%rbx)
    subq    $1, %r11

.Lscale_done:
    # RBX is now C + (i+1)*8? No, RBX started at C+i*n and moved by 8*(i+1).
    # We need the start of the row again for the j-loop.
    # Recalculate RBX = C + i*n
    movq    %r12, %rax
    imulq   %rbp, %rax
    leaq    (%r14, %rax, 8), %rbx   # RBX = C + i * n

    # --- j-loop: j from 0 to i ---
    xorl    %r11d, %r11d        # R11 = j = 0

.Lj_loop:
    cmpq    %rbp, %r11
    jg      .Lnext_i

    # Calculate A row j pointer: A + j * m
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %r9    # R9 = A + j * m

    # Dot product of A[i] (R10) and A[j] (R9)
    movq    %r10, %rax          # RAX = ptr A_i
    movq    %r9,  %rdx          # RDX = ptr A_j
    movq    %r13, %rcx          # RCX = m (k count)

    xorps   %xmm2, %xmm2        # Accumulator low
    xorps   %xmm3, %xmm3        # Accumulator high

.Lk_loop:
    testq   %rcx, %rcx
    jz      .Lk_done

    cmpq    $2, %rcx
    jl      .Lk_one

    movupd  (%rax), %xmm4
    movupd  (%rdx), %xmm5
    mulpd   %xmm5, %xmm4        # XMM4 = A_i * A_j (2 elements)
    addpd   %xmm4, %xmm2        # Accumulate
    addq    $16, %rax
    addq    $16, %rdx
    subq    $2, %rcx
    jmp     .Lk_loop

.Lk_one:
    movsd   (%rax), %xmm4
    movsd   (%rdx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    addq    $8, %rax
    addq    $8, %rdx
    subq    $1, %rcx
    jmp     .Lk_loop

.Lk_done:
    # Sum the two halves of XMM2
    # XMM2 = [sum_low, sum_high]
    # We need sum_low + sum_high
    movhlps %xmm2, %xmm3
    addsd   %xmm3, %xmm2        # XMM2 low = dot product

    # C[i][j] += alpha * dot_product
    # C[i][j] is at RBX + j*8
    leaq    (%rbx, %r11, 8), %r8   # R8 = &C[i][j]

    movsd   (%r8), %xmm3
    mulsd   %xmm6, %xmm2        # XMM6 = alpha
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8)

    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %rbp
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
