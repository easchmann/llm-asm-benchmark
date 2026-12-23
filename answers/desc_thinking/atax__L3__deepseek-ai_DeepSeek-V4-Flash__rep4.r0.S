    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq  $8, %rsp       # align stack to 16 bytes (already 8 after pushes, we pushed 6*8=48 => total 56, sub 8 => 64 aligned)

    # We'll use:
    #   r10 = m, r11 = n  (copy for inner loops)
    movq %rdi, %r10
    movq %rsi, %r11

    # First compute tmp = A * x  (size m)
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # Use AVX2 to process 4 doubles at a time.

    xorl %ebx, %ebx            # i = 0
.Ltmp_loop:
    cmpq %r10, %rbx
    jge .Ltmp_done

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator (4 doubles) = 0
    xorl %r12d, %r12d           # j = 0
    movq %rbx, %rax
    imulq %r11, %rax            # i*n
    leaq (%rdx,%rax,8), %r13    # A + i*n (as double*)
    movq %r13, %r14             # row pointer

.Ltmp_inner:
    cmpq %r11, %r12
    jge .Ltmp_inner_done

    # Process 4 doubles at a time if possible
    movq %r11, %r15
    subq %r12, %r15            # remaining = n - j
    cmpq $4, %r15
    jl  .Ltmp_scalar

    vmovupd (%r14,%r12,8), %ymm1       # load A[i*n + j .. j+3]
    vmovupd (%rcx,%r12,8), %ymm2       # load x[j .. j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0    # acc += A * x
    addq $4, %r12
    jmp .Ltmp_inner

.Ltmp_scalar:
    # scalar remainder
    movsd (%r14,%r12,8), %xmm1
    movsd (%rcx,%r12,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq %r12
    jmp .Ltmp_inner

.Ltmp_inner_done:
    # Store the accumulator (sum of 4 lanes) into tmp[i]
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r9,%rbx,8)
    incq %rbx
    jmp .Ltmp_loop

.Ltmp_done:

    # Now compute y = A^T * tmp   (size n)
    # y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    xorl %ebx, %ebx            # j = 0
.Ly_loop:
    cmpq %r11, %rbx
    jge .Ly_done

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator
    xorl %r12d, %r12d           # i = 0
.Ly_inner:
    cmpq %r10, %r12
    jge .Ly_inner_done

    # i*n + j
    movq %r12, %rax
    imulq %r11, %rax
    addq %rbx, %rax
    movsd (%rdx,%rax,8), %xmm1   # A[i*n + j]
    movsd (%r9,%r12,8), %xmm2    # tmp[i]
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq %r12
    jmp .Ly_inner

.Ly_inner_done:
    movsd %xmm0, (%r8,%rbx,8)    # y[j] = sum
    incq %rbx
    jmp .Ly_loop

.Ly_done:
    # Restore stack and return
    addq  $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
