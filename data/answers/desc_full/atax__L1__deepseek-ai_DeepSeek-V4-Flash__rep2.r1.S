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

    # Save m and n for later use
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n

    # Step 1: Zero out y[0..n-1]
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %r13, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%r8,%rax,8)     # y[rax] = 0.0
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Step 2: For each row i from 0 to m-1
    xorl    %r14d, %r14d            # r14 = i (row index)

.Lrow_loop:
    cmpq    %r12, %r14              # if i >= m, done
    jge     .Ldone

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # Vectorized dot product with AVX2, processing 4 doubles at a time

    # Compute row offset: i * n
    movq    %r14, %rax
    imulq   %r13, %rax              # rax = i * n

    # Pointer arithmetic
    leaq    (%rdx,%rax,8), %rbp     # rbp = A + i*n (row pointer)
    movq    %rcx, %rbx              # rbx = x pointer

    # Initialize accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Process main vectorized loop (4 elements at a time)
    movq    %r13, %rcx              # rcx = n
    shrq    $2, %rcx                # rcx = n/4 (number of vector iterations)
    shlq    $2, %rcx                # rcx = 4*(n/4) = largest multiple of 4 <= n
    movq    %rcx, %r15              # r15 = vector_bound

    xorl    %edx, %edx              # edx = j (vector index)

.Ldot_vec:
    cmpq    %r15, %rdx
    jge     .Ldot_vec_done
    vmovupd (%rbp,%rdx,8), %ymm1    # A[i][j..j+3]
    vmovupd (%rbx,%rdx,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rdx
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
    andq    $3, %rax                # rax = remainder
    testq   %rax, %rax
    jz      .Ldot_scalar_done

    # Scalar remainder loop
    xorl    %ecx, %ecx              # ecx = remainder index
.Ldot_scalar:
    cmpq    %rax, %rcx
    jge     .Ldot_scalar_done
    movsd   (%rbp,%r15,8), %xmm1    # A[i][j] (j = r15)
    movsd   (%rbx,%r15,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r15                    # increment j
    incq    %rcx
    jmp     .Ldot_scalar

.Ldot_scalar_done:
    # Store tmp[i]
    movq    %r14, %rax
    imulq   %r13, %rax              # rax = i * n (for indexing into tmp, but need just i)
    movsd   %xmm0, (%r9,%r14,8)     # tmp[i] = sum  (since tmp has m elements, index by i)

    # Step 3: For each column j, y[j] += A[i][j] * tmp[i]
    # We can use scalar loop here since we need to update each y[j]
    movq    %r14, %rax
    imulq   %r13, %rax              # rax = i * n (row offset for A)
    movsd   (%r9,%r14,8), %xmm0     # load tmp[i] into xmm0

    xorl    %ecx, %ecx              # j = 0

.Ly_loop:
    cmpq    %r13, %rcx
    jge     .Ly_loop_done
    movsd   (%rdx,%rax,8), %xmm1    # A[i][j]  (note: rdx still points to A)
    mulsd   %xmm0, %xmm1            # A[i][j] * tmp[i]
    addsd   (%r8,%rcx,8), %xmm1     # y[j] + A[i][j]*tmp[i]
    movsd   %xmm1, (%r8,%rcx,8)     # y[j] = new value
    incq    %rcx
    incq    %rax                    # advance row pointer
    jmp     .Ly_loop

.Ly_loop_done:
    # Increment row counter
    incq    %r14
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
