# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp = A * x
# y   = A^T * tmp
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

.text
.globl atax
.type atax, @function
atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r10          # m
    movq    %rsi, %r11          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # x
    movq    %r8,  %r14          # y
    movq    %r9,  %r15          # tmp

    # First zero y[0..n-1]
    xorq    %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
.zero_y_loop:
    cmpq    %r11, %rax
    jge     .zero_y_done
    movq    %rax, %rbx
    addq    $4, %rbx
    cmpq    %r11, %rbx
    jg      .zero_y_scalar
    vmovupd %ymm0, (%r14,%rax,8)
    movq    %rbx, %rax
    jmp     .zero_y_loop
.zero_y_scalar:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    jmp     .zero_y_loop
.zero_y_done:

    xorq    %rbx, %rbx          # i = 0, row index
.row_loop:
    cmpq    %r10, %rbx
    jge     .row_loop_done

    # compute tmp[i] = dot(A[i,:], x)
    movq    %rbx, %rax
    imulq   %r11, %rax          # i*n
    leaq    (%r12,%rax,8), %rcx # &A[i*0... row start]

    vxorpd  %ymm1, %ymm1, %ymm1 # accumulator vector
    xorq    %rdx, %rdx          # j = 0

.dot_loop:
    movq    %rdx, %rax
    addq    $4, %rax
    cmpq    %r11, %rax
    jg      .dot_tail
    vmovupd (%rcx,%rdx,8), %ymm2
    vmovupd (%r13,%rdx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %rax, %rdx
    jmp     .dot_loop

.dot_tail:
    # horizontal sum of ymm1 into scalar xmm0
    vextractf128 $1, %ymm1, %xmm4
    vextractf128 $0, %ymm1, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5    # xmm5[0] = sum

    # remaining scalar elements
.dot_scalar_loop:
    cmpq    %r11, %rdx
    jge     .dot_scalar_done
    vmovsd  (%rcx,%rdx,8), %xmm6
    vmovsd  (%r13,%rdx,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rdx
    jmp     .dot_scalar_loop
.dot_scalar_done:

    vmovsd  %xmm5, (%r15,%rbx,8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm1 for the y += A[i,:] * tmp[i] update
    vmovddup %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm1   # ymm1 = tmp[i] broadcast to all 4 lanes

    xorq    %rdx, %rdx
.axpy_loop:
    movq    %rdx, %rax
    addq    $4, %rax
    cmpq    %r11, %rax
    jg      .axpy_tail
    vmovupd (%rcx,%rdx,8), %ymm2        # A[i,j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # * tmp[i]
    vmovupd (%r14,%rdx,8), %ymm3        # y[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r14,%rdx,8)
    movq    %rax, %rdx
    jmp     .axpy_loop

.axpy_tail:
    cmpq    %r11, %rdx
    jge     .axpy_done
    vmovsd  (%rcx,%rdx,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6         # xmm5 low = tmp[i]
    vmovsd  (%r14,%rdx,8), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm7
    vmovsd  %xmm7, (%r14,%rdx,8)
    incq    %rdx
    jmp     .axpy_tail
.axpy_done:

    incq    %rbx
    jmp     .row_loop

.row_loop_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, .-atax
