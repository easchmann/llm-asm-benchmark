    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    # Save arguments in callee-saved registers since we'll clobber them
    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # x
    # r8 = y, r9 = tmp stay as is (they're callee-saved after r9)

    # zero y[0..n-1]
    xorl    %eax, %eax
.Lzero_y:
    cmpq    %rax, %r13
    jge     .Lzero_y_done
    movsd   %xmm0, 0(%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_y
.Lzero_y_done:

    # main loop over i = 0 .. m-1
    xorl    %r10d, %r10d           # i = 0
.Li_loop:
    cmpq    %r10, %r12
    jge     .Li_loop_done

    # compute tmp[i] = sum_j A[i*n+j] * x[j]
    movq    %r10, %rax
    imulq   %r13, %rax              # rax = i*n
    shlq    $3, %rax                # bytes offset for A row

    pxor    %xmm1, %xmm1            # accumulator for tmp
    xorl    %r11d, %r11d            # j = 0

.Ltmp_loop:
    cmpq    %r11, %r13
    jle     .Ltmp_done

    movsd   0(%r14,%rax,1), %xmm2   # A[i*n+j]
    mulsd   0(%r15,%r11,8), %xmm2   # * x[j]
    addsd   %xmm2, %xmm1
    addq    $8, %rax
    incq    %r11
    jmp     .Ltmp_loop
.Ltmp_done:
    movsd   %xmm1, 0(%r9,%r10,8)    # store tmp[i]

    # now for j : y[j] += A[i*n+j] * tmp[i]
    movq    %r10, %rax
    imulq   %r13, %rax
    shlq    $3, %rax

    movsd   0(%r9,%r10,8), %xmm3    # load tmp[i]
    xorl    %r11d, %r11d            # j = 0

.Ly_loop:
    cmpq    %r11, %r13
    jle     .Ly_done
    movsd   0(%r14,%rax,1), %xmm4   # A[i*n+j]
    mulsd   %xmm3, %xmm4            # * tmp[i]
    addsd   0(%r8,%r11,8), %xmm4    # + y[j]
    movsd   %xmm4, 0(%r8,%r11,8)
    addq    $8, %rax
    incq    %r11
    jmp     .Ly_loop
.Ly_done:

    incq    %r10
    jmp     .Li_loop
.Li_loop_done:

    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   atax, .-atax
