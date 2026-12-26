    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Save m and n in callee-saved registers
    movq    %rdi, %r12              # r12 = m (original)
    movq    %rsi, %r13              # r13 = n (original)

    # Save original pointers
    movq    %rdx, %r14              # r14 = A (base)
    movq    %rcx, %rbx              # rbx = x (base)
    movq    %r8, %rbp               # rbp = y (base)
    movq    %r9, %r15               # r15 = tmp (base)

    # Step 1: Zero out y[0..n-1]
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero_loop:
    cmpq    %r13, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%rbp,%rax,8)    # y[rax] = 0.0
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Step 2: For each row i from 0 to m-1
    xorl    %r8d, %r8d              # r8 = i (row index)

.Lrow_loop:
    cmpq    %r12, %r8              # compare i with m
    jge     .Ldone

    # Compute row offset: i * n
    movq    %r8, %rax
    imulq   %r13, %rax              # rax = i * n

    # Row pointer for A
    leaq    (%r14,%rax,8), %rcx     # rcx = A + i*n (row pointer)

    # Initialize accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Process main vectorized loop (4 elements at a time) for dot product
    movq    %r13, %rdx              # rdx = n
    shrq    $2, %rdx                # rdx = n/4
    shlq    $2, %rdx                # rdx = 4*(n/4)
    xorl    %r9d, %r9d              # r9 = j (vector index)

.Ldot_vec:
    cmpq    %rdx, %r9
    jge     .Ldot_vec_done
    vmovupd (%rcx,%r9,8), %ymm1     # A[i][j..j+3]
    vmovupd (%rbx,%r9,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .Ldot_vec

.Ldot_vec_done:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      # sum in xmm0[0]

    # Handle remainder (n % 4)
    movq    %r13, %rax
    andq    $3, %rax                # rax = n % 4
    testq   %rax, %rax
    jz      .Ldot_scalar_done

    # Scalar remainder loop
    movq    %rdx, %r9               # start at vector_bound
    xorl    %r11d, %r11d            # r11 = counter
.Ldot_scalar:
    cmpq    %rax, %r11
    jge     .Ldot_scalar_done
    movsd   (%rcx,%r9,8), %xmm1     # A[i][j]
    movsd   (%rbx,%r9,8), %xmm2     # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r9
    incq    %r11
    jmp     .Ldot_scalar

.Ldot_scalar_done:
    # Store tmp[i]
    movsd   %xmm0, (%r15,%r8,8)    # tmp[i] = sum

    # Step 3: For each column j, y[j] += A[i][j] * tmp[i]
    movq    %r8, %rax
    imulq   %r13, %rax              # rax = i * n (row offset for A)
    movsd   (%r15,%r8,8), %xmm0    # load tmp[i]

    xorl    %r9d, %r9d              # j = 0
    movq    %rax, %r10              # save row offset in r10

.Ly_loop:
    cmpq    %r13, %r9
    jge     .Ly_loop_done
    movsd   (%r14,%r10,8), %xmm1    # A[i][j]  (use r10 for row offset)
    mulsd   %xmm0, %xmm1            # A[i][j] * tmp[i]
    addsd   (%rbp,%r9,8), %xmm1     # y[j] + ...
    movsd   %xmm1, (%rbp,%r9,8)     # y[j] = new value
    incq    %r9
    incq    %r10
    jmp     .Ly_loop

.Ly_loop_done:
    # Increment row counter
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size   atax, .-atax
.section .note.GNU-stack,"",@progbits
