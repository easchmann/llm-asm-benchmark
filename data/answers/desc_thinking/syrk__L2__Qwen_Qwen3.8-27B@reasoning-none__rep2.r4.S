# x86-64 Linux System V ABI
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Registers on entry:
#   rdi = n
#   rsi = m
#   rdx = alpha (bit pattern of double)
#   rcx = beta  (bit pattern of double)
#   r8  = C
#   r9  = A

    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Load alpha and beta into XMM registers
    # rdx and rcx contain the bit patterns
    movq    %rdx, %xmm0       # xmm0 = alpha
    movq    %rcx, %xmm1       # xmm1 = beta

    # Save pointers
    movq    %r8,  %r12        # r12 = C
    movq    %r9,  %r13        # r13 = A

    # i loop: i = 0 to n-1
    xorl    %r15d, %r15d      # r15 = i

.loop_i:
    cmpq    %rdi, %r15
    jge     .done

    # j loop: j = 0 to i
    xorl    %r14d, %r14d      # r14 = j

.loop_j:
    cmpq    %r15, %r14
    jg      .next_i

    # Compute pointer to A[i][0]
    movq    %r15, %rax
    imulq   %rsi, %rax        # rax = i * m
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r10        # r10 = &A[i][0]

    # Compute pointer to A[j][0]
    movq    %r14, %rax
    imulq   %rsi, %rax        # rax = j * m
    shlq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r11        # r11 = &A[j][0]

    # Compute dot product of A[i][0..m-1] and A[j][0..m-1]
    vxorps  %xmm2, %xmm2, %xmm2   # xmm2 = 0.0

    movq    %rsi, %rbx            # rbx = k = m, counting down

.dot_loop:
    testq   %rbx, %rbx
    jle     .dot_done

    # Load A[i][m - rbx] and A[j][m - rbx]
    # Since rbx starts at m and counts down to 1, index = m - rbx
    # When rbx = m, index = 0; when rbx = 1, index = m-1
    vmovsd  0(%r10), %xmm4
    vmovsd  0(%r11), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    addq    $8, %r10
    addq    $8, %r11

    subq    $1, %rbx
    jmp     .dot_loop

.dot_done:
    # xmm2 = dot product
    # Compute C[i][j] = alpha * dot + beta * C[i][j]
    movq    %r15, %rax
    imulq   %rdi, %rax        # rax = i * n
    addq    %r14, %rax        # rax = i * n + j
    shlq    $3, %rax
    addq    %r12, %rax        # rax = &C[i][j]

    vmovsd  (%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4   # beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * dot
    vaddsd  %xmm4, %xmm2, %xmm2   # result

    vmovsd  %xmm2, (%rax)

    addq    $1, %r14          # j += 1
    jmp     .loop_j

.next_i:
    addq    $1, %r15          # i += 1
    jmp     .loop_i

.done:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
