.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
# r is on stack at 8(%rsp) after return address

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load r pointer
    movq    16(%rbp), %r10    # r

    # Zero out s[0..m-1] using SSE
    xorl    %eax, %eax
    xorps   %xmm0, %xmm0
.Lzero_s:
    cmpq    %rdi, %rax
    jge     .Lafter_zero_s
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_s
.Lafter_zero_s:

    # Outer loop over rows i = 0 .. n-1
    xorl    %r11d, %r11d      # i = 0
.Lrow_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    # row pointer = A + i*m
    movq    %r11, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r12

    # Compute q[i] = sum_j A[i*m+j] * p[j]
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lq_loop:
    cmpq    %rdi, %rax
    jge     .Lq_done
    movsd   (%r12,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lq_loop
.Lq_done:
    movsd   %xmm0, (%r8,%r11,8)

    # Update s[j] += r[i] * A[i][j] for all j
    movsd   (%r10,%r11,8), %xmm2
    xorl    %eax, %eax
.Ls_update_loop:
    cmpq    %rdi, %rax
    jge     .Ls_update_done
    movsd   (%r12,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ls_update_loop
.Ls_update_done:

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
