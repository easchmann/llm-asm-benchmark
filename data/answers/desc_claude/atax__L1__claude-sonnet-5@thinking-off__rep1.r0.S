# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m
# rsi = n
# rdx = A
# rcx = x
# r8  = y
# r9  = tmp

.globl atax
.type atax,@function

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r10      # m
    movq    %rsi, %r11      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # x
    movq    %r8,  %r14      # y
    movq    %r9,  %r15      # tmp

    # zero y[0..n-1]
    xorq    %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rbx
    shrq    $2, %rbx         # groups of 4
.zero_loop4:
    testq   %rbx, %rbx
    jz      .zero_rest_setup
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rbx
    jmp     .zero_loop4
.zero_rest_setup:
    movq    %r11, %rbx
.zero_loop1:
    cmpq    %rbx, %rax
    jge     .zero_done
    movsd   %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .zero_loop1
.zero_done:

    xorq    %rbx, %rbx        # i = 0
.row_loop:
    cmpq    %r10, %rbx
    jge     .done

    # row pointer = A + i*n
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12,%rax,8), %r8      # r8 = row pointer (A + i*n)

    # compute tmp[i] = sum_j row[j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator vector
    xorq    %rax, %rax              # j = 0
    movq    %r11, %rcx
    shrq    $2, %rcx                # n/4

.dot_loop4:
    testq   %rcx, %rcx
    jz      .dot_rest_setup
    vmovupd (%r8,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    decq    %rcx
    jmp     .dot_loop4

.dot_rest_setup:
    # horizontal sum of ymm1 into scalar xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1      # xmm1 low 2 doubles = sum pairs
    vhaddpd %xmm1, %xmm1, %xmm1      # xmm1[0] = total sum
    vmovsd  %xmm1, %xmm0, %xmm0
    movq    %r11, %rcx
.dot_loop1:
    cmpq    %rcx, %rax
    jge     .dot_done
    movsd   (%r8,%rax,8), %xmm2
    movsd   (%r13,%rax,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    jmp     .dot_loop1
.dot_done:
    movsd   %xmm0, (%r15,%rbx,8)     # tmp[i] = sum

    # broadcast tmp[i] into ymm5
    vmovddup %xmm0, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

    # y[j] += row[j] * tmp[i]
    xorq    %rax, %rax
    movq    %r11, %rcx
    shrq    $2, %rcx

.y_loop4:
    testq   %rcx, %rcx
    jz      .y_rest_setup
    vmovupd (%r8,%rax,8), %ymm2        # row[j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2        # * tmp[i]
    vmovupd (%r14,%rax,8), %ymm3       # y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jmp     .y_loop4

.y_rest_setup:
    movq    %r11, %rcx
.y_loop1:
    cmpq    %rcx, %rax
    jge     .y_done
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r14,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14,%rax,8)
    incq    %rax
    jmp     .y_loop1
.y_done:

    incq    %rbx
    jmp     .row_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size atax, .-atax
