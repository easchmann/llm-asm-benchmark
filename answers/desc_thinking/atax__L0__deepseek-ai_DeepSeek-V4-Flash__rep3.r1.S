    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp              # align stack

    # Save arguments in callee-saved registers
    movq    %rdi, %r12            # m
    movq    %rsi, %r13            # n
    movq    %rdx, %r14            # A
    movq    %rcx, %r15            # x
    movq    %r8, %rbx             # y
    movq    %r9, %r10             # tmp

    # Zero out y[0..n-1]
    xorl    %eax, %eax
.Lzero_y:
    cmpq    %r13, %rax
    jge     .Lzero_done
    movsd   (%rbx,%rax,8), %xmm0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_y
.Lzero_done:

    # For each i in [0, m):
    xorl    %ecx, %ecx            # i = 0
.Lloop_i:
    cmpq    %r12, %rcx
    jge     .Ldone

    # tmp[i] = 0.0
    movsd   (%r10,%rcx,8), %xmm0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10,%rcx,8)

    # Compute tmp[i] = sum_j A[i*n + j] * x[j]
    xorl    %edx, %edx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulate in ymm0 (8 doubles)

.Ldot:
    cmpq    %r13, %rdx
    jge     .Ldot_done
    # Compute index = i*n + j
    movq    %r13, %rax
    imulq   %rcx, %rax
    addq    %rdx, %rax
    vmovsd  (%r14,%rax,8), %xmm1
    vmovsd  (%r15,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .Ldot

.Ldot_done:
    # Store sum to tmp[i]
    vmovsd  %xmm0, (%r10,%rcx,8)

    # Now compute y[j] += A[i*n + j] * tmp[i] for all j
    xorl    %edx, %edx
    vmovsd  (%r10,%rcx,8), %xmm3   # tmp[i]
.Ladd_y:
    cmpq    %r13, %rdx
    jge     .Lnext_i
    # Compute index = i*n + j
    movq    %r13, %rax
    imulq   %rcx, %rax
    addq    %rdx, %rax
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rbx,%rdx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .Ladd_y

.Lnext_i:
    incq    %rcx
    jmp     .Lloop_i

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
