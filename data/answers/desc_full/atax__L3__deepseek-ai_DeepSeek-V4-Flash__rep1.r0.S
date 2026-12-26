    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Keep parameters in callee-saved regs
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8, %rbx           # y
    movq    %r9, %r10           # tmp

    # Compute tmp = A * x  (m × n) * (n × 1)
    xorq    %r11, %r11          # row index i = 0
.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Lrow_done

    # Initialize accumulator to 0 for this row
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax          # col index j = 0

.Lcol_loop:
    cmpq    %r13, %rax
    jge     .Lcol_done

    # Load A[i*n + j] and x[j], process 4 doubles per iteration
    leaq    (%r11,%r11,8), %rcx   # i*8 (not needed, we'll compute)
    imulq   %r13, %r11, %rcx     # i*n   (overwrites, careful)
    addq    %rax, %rcx           # i*n + j
    vmovupd (%r14,%rcx,8), %ymm1 # A[i*n + j..j+3]
    vmovupd (%r15,%rax,8), %ymm2 # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rax
    jmp     .Lcol_loop

.Lcol_done:
    # Horizontal sum of ymm0 into lowest double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)   # tmp[i] = sum

    incq    %r11
    jmp     .Lrow_loop

.Lrow_done:
    # Now compute y = A^T * tmp  (n × m) * (m × 1)
    xorq    %r11, %r11          # col index for output (n rows? no, n elements of y)

.Lout_loop:
    cmpq    %r13, %r11
    jge     .Lout_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax          # row index across A

.Lout_inner:
    cmpq    %r12, %rax
    jge     .Lout_inner_done

    # A[rax*n + r11] * tmp[rax]
    imulq   %r13, %rax, %rcx
    addq    %r11, %rcx
    vmovupd (%r14,%rcx,8), %ymm1    # A[rax*n+r11 .. +3]
    vmovupd (%r10,%rax,8), %ymm2    # tmp[rax .. +3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rax
    jmp     .Lout_inner

.Lout_inner_done:
    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rbx,%r11,8)   # y[j] = sum

    incq    %r11
    jmp     .Lout_loop

.Lout_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
