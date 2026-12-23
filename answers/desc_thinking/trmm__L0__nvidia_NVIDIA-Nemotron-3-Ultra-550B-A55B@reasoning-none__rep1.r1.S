.globl trmm
.type trmm, @function
.section .text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    # save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r14            # m
    movq    %rsi, %r15            # n
    movq    %rdx, %r13            # A
    movq    %rcx, %r12            # B
    vmovsd  %xmm0, %xmm10         # alpha

    # r14=m, r15=n, r13=A, r12=B, xmm10=alpha
    xorq    %rax, %rax            # i = 0
.Louter:
    cmpq    %r14, %rax
    jge     .Ldone

    # B_i = B + i*n*8
    movq    %rax, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r12, %rdi            # B_i

    # A_col_i = A + i*8
    leaq    (%r13,%rax,8), %rsi   # A_col_i

    xorq    %rdx, %rdx            # j = 0
.Linner_j:
    cmpq    %r15, %rdx
    jge     .Lnext_i

    # addr = B_i + j*8
    leaq    (%rdi,%rdx,8), %rcx

    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0
    movq    %rax, %r8
    addq    $1, %r8               # k = i+1
.Linner_k:
    cmpq    %r14, %r8
    jge     .Lend_k

    # A_k = A_col_i + k*m*8
    movq    %r8, %r9
    imulq   %r14, %r9
    shlq    $3, %r9
    addq    %rsi, %r9             # A_k

    # B_k = B + k*n*8 + j*8
    movq    %r8, %r10
    imulq   %r15, %r10
    shlq    $3, %r10
    addq    %r12, %r10            # B + k*n*8
    movq    %rdx, %r11
    shlq    $3, %r11
    addq    %r11, %r10            # B_k

    vmovsd  (%r9), %xmm1          # A[k*m + i]
    vmovsd  (%r10), %xmm2         # B[k*n + j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .Linner_k
.Lend_k:
    # B[i*n + j] = alpha * (B[i*n + j] + sum)
    vmovsd  (%rcx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    incq    %rdx
    jmp     .Linner_j
.Lnext_i:
    incq    %rax
    jmp     .Louter
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size trmm, .-trmm
