    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # L
    movq    %rdx, %r14        # x
    movq    %rcx, %r15        # y

    xorl    %ebp, %ebp        # i = 0

.Lrow_loop:
    cmpq    %r12, %rbp
    jge     .Ldone

    vxorpd  %ymm0, %ymm0, %ymm0   # row accumulator (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # for scalar remainder

    # Compute L + i*n
    movq    %rbp, %rax
    imulq   %r12, %rax          # i*n
    leaq    (%r13,%rax,8), %r10 # &L[i*n]

    xorl    %ebx, %ebx          # j = 0

.Lcol_loop:
    cmpq    %rbp, %rbx
    jg      .Lcol_done          # j > i → done

    # Try to process 4 columns at once if j+4 <= i+1
    leaq    4(%rbx), %rax
    cmpq    %rbp, %rax
    jg      .Lscalar            # j+4 > i → scalar remainder

    # Vector path: load x[j..j+3]
    vmovupd (%r14,%rbx,8), %ymm4

    # L[i*n + j .. j+3]
    vmovupd (%r10,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    addq    $4, %rbx
    jmp     .Lcol_loop

.Lscalar:
    # Process one column at a time until j > i
.Lscalar_loop:
    cmpq    %rbp, %rbx
    jg      .Lcol_done

    movsd   (%r14,%rbx,8), %xmm4   # x[j]
    movsd   (%r10,%rbx,8), %xmm5   # L[i*n+j]
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %rbx
    jmp     .Lscalar_loop

.Lcol_done:
    # Combine vector and scalar accumulators
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store y[i]
    vmovsd  %xmm0, (%r15,%rbp,8)

    incq    %rbp
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
