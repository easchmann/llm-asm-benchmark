    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = s
    #   r8 = q, r9 = p, 16(%rbp) = r
    movq    %rdi, %r12              # r12 = m
    movq    %rsi, %r13              # r13 = n
    movq    %rdx, %r14              # r14 = A
    movq    %rcx, %r15              # r15 = s
    movq    %r8, %rbx               # rbx = q
    movq    16(%rbp), %r11          # r11 = r

    movq    %r12, %r8
    andq    $-4, %r8                # r8 = m rounded down to a multiple of 4

    # Initialize all of s to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lzero_s_vector:
    cmpq    %r8, %rax
    jge     .Lzero_s_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s_vector

.Lzero_s_scalar:
    cmpq    %r12, %rax
    jge     .Ls_initialized
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_s_scalar

.Ls_initialized:
    movq    %r14, %rdx              # rdx = current row of A
    xorl    %r10d, %r10d            # r10 = row index i

    # Process one matrix row at a time, computing its contribution to
    # both q[i] and s.  Thus A is read only once.
.Lrow_loop:
    cmpq    %r13, %r10
    jge     .Lfinished

    vxorpd  %ymm4, %ymm4, %ymm4     # partial sums for q[i]
    vbroadcastsd (%r11,%r10,8), %ymm2
    xorl    %eax, %eax              # eax/ecx-backed rax = column index j

.Lrow_vector_loop:
    cmpq    %r8, %rax
    jge     .Lrow_vector_done

    vmovupd (%rdx,%rax,8), %ymm0    # four elements of A
    vmovupd (%r9,%rax,8), %ymm1     # four elements of p

    # q[i] accumulator += A[i,j:j+4] * p[j:j+4]
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4

    # s[j:j+4] += A[i,j:j+4] * r[i]
    vmovupd (%r15,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector_loop

.Lrow_vector_done:
    # Horizontally reduce the four q[i] partial sums into xmm4.
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

.Lrow_scalar_loop:
    cmpq    %r12, %rax
    jge     .Lrow_done

    vmovsd  (%rdx,%rax,8), %xmm0    # A[i,j]

    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4     # q[i] += A[i,j] * p[j]

    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)    # s[j] += A[i,j] * r[i]

    incq    %rax
    jmp     .Lrow_scalar_loop

.Lrow_done:
    vmovsd  %xmm4, (%rbx,%r10,8)    # store q[i]
    leaq    (%rdx,%r12,8), %rdx     # advance A by one row
    incq    %r10
    jmp     .Lrow_loop

.Lfinished:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
