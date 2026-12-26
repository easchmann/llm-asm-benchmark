    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rbp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8, %rbx           # rbx = q
    movq    %r9, %r10           # r10 = p
    movq    16(%rbp), %r11      # r11 = r

    # Zero out s[0..m-1]
    xorl    %eax, %eax
.zero_s_loop:
    cmpq    %r12, %rax
    jge     .zero_s_done
    movsd   (%r15,%rax,8), %xmm0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .zero_s_loop
.zero_s_done:

    # Outer loop over i = 0 .. n-1
    xorl    %eax, %eax          # i = 0
.outer_loop:
    cmpq    %r13, %rax
    jge     .done

    # q[i] = 0.0
    movsd   (%rbx,%rax,8), %xmm0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rax,8)

    # Compute row pointer = A + i*m
    movq    %r12, %rdx
    imulq   %rax, %rdx          # dx = i*m
    leaq    (%r14,%rdx,8), %r8  # r8 = &A[i*m]

    # Load r[i]
    movsd   (%r11,%rax,8), %xmm15

    # Inner loop over j = 0 .. m-1
    xorl    %ecx, %ecx          # j = 0
.inner_loop:
    cmpq    %r12, %rcx
    jge     .inner_done

    # Load A[i*m+j]
    movsd   (%r8,%rcx,8), %xmm0

    # q[i] += A[i*m+j] * p[j]
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%rax,8)

    # s[j] += r[i] * A[i*m+j]
    mulsd   %xmm15, %xmm0
    movsd   (%r15,%rcx,8), %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r15,%rcx,8)

    incq    %rcx
    jmp     .inner_loop

.inner_done:
    incq    %rax
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
