    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # Save callee-saved registers we will use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers (rbx is used for tmp)
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8,  %rbp          # y  (we'll use rbp, but restore it before ret)
    movq    %r9,  %rbx          # tmp

    # Zero out tmp vector of length m
    xorl    %eax, %eax
.Lzero_tmp:
    cmpq    %r12, %rax
    jge     .Lzero_tmp_done
    movq    $0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_tmp
.Lzero_tmp_done:

    # First step: tmp = A * x
    # Loop over rows i = 0..m-1
    xorl    %r10d, %r10d       # i = 0
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Lrow_loop_done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    xorl    %r11d, %r11d          # j = 0

.Lcol_loop:
    cmpq    %r13, %r11
    jge     .Lcol_loop_done

    # Load A[i*n + j] and x[j] into ymm registers
    movq    %r13, %rax
    imulq   %r10, %rax
    addq    %r11, %rax
    leaq    (%r14,%rax,8), %rdx   # &A[i*n + j]

    vmovupd (%rdx), %ymm1         # A values (8 in parallel)
    leaq    (%r15,%r11,8), %rcx
    vmovupd (%rcx), %ymm2         # x values

    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq    $8, %r11
    jmp     .Lcol_loop

.Lcol_loop_done:
    # Horizontal add of ymm0 -> scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r10,8)   # tmp[i] = sum

    incq    %r10
    jmp     .Lrow_loop
.Lrow_loop_done:

    # Second step: y = A^T * tmp
    # Loop over j = 0..n-1 (output elements)
    xorl    %r10d, %r10d        # j = 0
.Lout_loop:
    cmpq    %r13, %r10
    jge     .Lout_loop_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d        # i = 0

.Lin_loop:
    cmpq    %r12, %r11
    jge     .Lin_loop_done

    # A^T element: A[i*n + j]
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r10, %rax
    leaq    (%r14,%rax,8), %rdx

    vmovupd (%rdx), %ymm1         # A values
    movq    (%rbx,%r11,8), %xmm2  # tmp[i] (scalar)
    vbroadcastsd %xmm2, %ymm2

    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq    $8, %r11
    jmp     .Lin_loop

.Lin_loop_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r10,8)  # y[j] = sum

    incq    %r10
    jmp     .Lout_loop
.Lout_loop_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
