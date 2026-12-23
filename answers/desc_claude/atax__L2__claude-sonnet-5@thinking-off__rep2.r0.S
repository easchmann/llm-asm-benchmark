# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes y = A^T * (A * x), using tmp as scratch space for A*x.
#
# Args (SysV ABI):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .text
    .globl atax
    .type atax, @function
atax:
    # Save args into non-clobbered registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # x
    movq    %r8,  %rbx      # y
    movq    %r9,  %rbp      # tmp

    # First zero y[0..n-1]
    xorq    %rcx, %rcx
.zero_y_loop:
    cmpq    %r13, %rcx
    jge     .zero_y_done
    movq    $0, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .zero_y_loop
.zero_y_done:

    # Compute tmp[i] = dot(A[i,:], x[:]) for i in [0,m)
    xorq    %r8, %r8           # r8 = i
.row_loop:
    cmpq    %r12, %r8
    jge     .row_loop_done

    # row pointer = A + i*n*8
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r14,%rax,8), %r9   # r9 = &A[i*n]

    xorq    %rdx, %rdx           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator vector

    movq    %r13, %rcx
    andq    $-4, %rcx            # n rounded down to multiple of 4

.col_loop_vec:
    cmpq    %rcx, %rdx
    jge     .col_loop_vec_done
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%r15,%rdx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rdx
    jmp     .col_loop_vec

.col_loop_vec_done:
    # horizontal sum of ymm0 into xmm3 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3   # xmm3 = partial sum

.col_loop_scalar:
    cmpq    %r13, %rdx
    jge     .col_loop_scalar_done
    vmovsd  (%r9,%rdx,8), %xmm1
    vmovsd  (%r15,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rdx
    jmp     .col_loop_scalar

.col_loop_scalar_done:
    vmovsd  %xmm3, (%rbp,%r8,8)   # tmp[i] = sum

    # Now accumulate y[j] += tmp[i] * A[i,j] for all j
    vbroadcastsd (%rbp,%r8,8), %ymm4   # broadcast tmp[i]

    xorq    %rdx, %rdx
.col_loop2_vec:
    cmpq    %rcx, %rdx
    jge     .col_loop2_vec_done
    vmovupd (%rbx,%rdx,8), %ymm5       # y[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm6        # A[i,j..j+3]
    vfmadd231pd %ymm6, %ymm4, %ymm5
    vmovupd %ymm5, (%rbx,%rdx,8)
    addq    $4, %rdx
    jmp     .col_loop2_vec

.col_loop2_vec_done:
    vmovsd  (%rbp,%r8,8), %xmm3    # scalar tmp[i] value
.col_loop2_scalar:
    cmpq    %r13, %rdx
    jge     .col_loop2_scalar_done
    vmovsd  (%rbx,%rdx,8), %xmm5
    vmovsd  (%r9,%rdx,8), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .col_loop2_scalar
.col_loop2_scalar_done:

    incq    %r8
    jmp     .row_loop

.row_loop_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
