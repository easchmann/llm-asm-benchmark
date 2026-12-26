    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V AMD64 calling convention:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A
    #   r8  = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha
    movapd  %xmm0, %xmm1

    # r14 = m, r13 = n, r12 = A, r15 = B
    movq    %rdi, %r14        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r12        # A
    movq    %r8,  %r15        # B

    # i = 0
    xorl    %ebx, %ebx        # i = 0

.Li_loop:
    cmpq    %rbx, %r14        # if i >= m, exit
    jge     .Ldone

    # j = 0
    xorl    %ecx, %ecx        # j = 0

.Lj_loop:
    cmpq    %rcx, %r13        # if j >= n, next i
    jge     .Lnext_i

    # k = i + 1
    leaq    1(%rbx), %r11     # k = i + 1

    # sum = 0.0
    xorpd   %xmm2, %xmm2      # xmm2 = 0.0 (sum)

    # For k from i+1 to m-1:
    #   sum += A[k*m + i] * B[k*n + j]
    #   k++

.Lk_loop:
    cmpq    %r11, %r14        # if k >= m, exit inner
    jge     .Lapply_alpha

    # Compute A[k*m + i]
    # A is at r12, element (k, i) is at A + k*m + i
    movq    %r11, %rax
    imulq   %r14, %rax        # rax = k * m
    addq    %rbx, %rax        # rax = k * m + i
    leaq    (%r12,%rax,8), %rax  # rax = &A[k*m + i]
    movsd   (%rax), %xmm3     # xmm3 = A[k*m + i]

    # Compute B[k*n + j]
    movq    %r11, %rax
    imulq   %r13, %rax        # rax = k * n
    addq    %rcx, %rax        # rax = k * n + j
    leaq    (%r15,%rax,8), %rax  # rax = &B[k*n + j]
    movsd   (%rax), %xmm4     # xmm4 = B[k*n + j]

    # sum += xmm3 * xmm4
    mulsd   %xmm4, %xmm3      # xmm3 = A[k*m+i] * B[k*n+j]
    addsd   %xmm3, %xmm2      # xmm2 = sum

    # k++
    incq    %r11
    jmp     .Lk_loop

.Lapply_alpha:
    # B[i*n + j] += sum
    # B[i*n + j] is at B + i*n + j
    movq    %rbx, %rax
    imulq   %r13, %rax        # rax = i * n
    addq    %rcx, %rax        # rax = i * n + j
    leaq    (%r15,%rax,8), %rax  # rax = &B[i*n + j]

    movsd   (%rax), %xmm3     # xmm3 = B[i*n + j]
    addsd   %xmm2, %xmm3      # xmm3 = B[i*n + j] + sum
    # Multiply by alpha
    mulsd   %xmm1, %xmm3      # xmm3 = alpha * (B[i*n + j] + sum)
    movsd   %xmm3, (%rax)     # B[i*n + j] = xmm3

    # j++
    incq    %rcx
    jmp     .Lj_loop

.Lnext_i:
    # i++
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
