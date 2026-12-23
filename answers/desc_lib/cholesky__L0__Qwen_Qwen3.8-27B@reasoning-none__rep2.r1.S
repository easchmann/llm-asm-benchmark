.text
.globl cholesky
.type cholesky, @function

cholesky:
    # System V ABI: rdi = n, rsi = A
    # Return value in rax (long)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = A

    # j loop: j = 0 to n-1
    movq    $0, %r13            # r13 = j

.chol_outer:
    cmpq    %r15, %r13
    jge     .chol_done

    # d = A[j*n + j]
    movq    %r13, %rax
    movq    %r15, %rcx
    imulq   %rcx, %rax          # rax = j * n
    addq    %r13, %rax          # rax = j*n + j
    movq    %rax, %r14
    imulq   $8, %r14            # r14 = (j*n + j) * 8
    addq    %r12, %r14          # r14 = &A[j*n + j]

    movsd   (%r14), %xmm0       # xmm0 = d = A[j*n+j]

    # for k = 0 to j-1: d -= A[j*n+k] * A[j*n+k]
    movq    $0, %rbx            # k = 0
.chol_d_inner:
    cmpq    %r13, %rbx
    jge     .chol_d_done

    # idx = j*n + k
    movq    %r13, %rax
    movq    %r15, %rcx
    imulq   %rcx, %rax          # rax = j*n
    addq    %rbx, %rax          # rax = j*n + k
    imulq   $8, %rax
    addq    %r12, %rax          # rax = &A[j*n+k]

    movsd   (%rax), %xmm1       # xmm1 = A[j*n+k]
    mulsd   %xmm1, %xmm1        # xmm1 = A[j*n+k]^2
    subsd   %xmm1, %xmm0        # d -= A[j*n+k]^2

    incq    %rbx
    jmp     .chol_d_inner

.chol_d_done:
    # if (!(d > 0.0)) return j + 1
    # ucomisd compares xmm0 with 0.0
    # Need to load 0.0 into a register or use ucomisd with memory
    # ucomisd $0.0 is not valid; we need to use a register or memory operand
    # Let's use a constant in memory or compare differently
    # Actually, we can use ucomisd with a double constant in memory
    # Or better: use ucomisd with 0.0 via a register
    # Let's just use ucomisd with a zero double loaded from memory
    # Alternatively, we can use:
    #   ucomisd %xmm0, %xmm1
    # but we need 0.0
    # Let's store 0.0 to stack and compare
    movsd   (%r14), %xmm0       # reload d (since ucomisd doesn't destroy source? Actually it does set flags but doesn't change xmm0)
    # Actually ucomisd doesn't modify the source operands, only sets flags
    # But we need to compare with 0.0
    # Let's use: mov $0, %rax; cvtsi2sd %rax, %xmm1; ucomisd %xmm1, %xmm0
    # That works!
    xorl    %eax, %eax
    cvtsi2sd %rax, %xmm1        # xmm1 = 0.0
    ucomisd %xmm1, %xmm0        # compare xmm0 (d) with xmm1 (0.0)
    jna     .chol_fail          # if !(d > 0) i.e. d <= 0 or NaN, CF or ZF set

    # d = sqrt(d)
    sqrtsd  %xmm0, %xmm0

    # A[j*n + j] = d
    movsd   %xmm0, (%r14)

    # Save d in xmm1 for use in inner i loop
    movsd   %xmm0, %xmm1

    # for i = j+1 to n-1:
    leaq    1(%r13), %r14       # r14 = i = j+1

.chol_i_loop:
    cmpq    %r15, %r14
    jge     .chol_i_done

    # s = A[i*n + j]
    movq    %r14, %rax
    movq    %r15, %rcx
    imulq   %rcx, %rax          # rax = i*n
    addq    %r13, %rax          # rax = i*n + j
    imulq   $8, %rax
    addq    %r12, %rax          # rax = &A[i*n+j]

    movsd   (%rax), %xmm2       # xmm2 = s

    # for k = 0 to j-1: s -= A[i*n+k] * A[j*n+k]
    movq    $0, %rbx            # k = 0
.chol_s_inner:
    cmpq    %r13, %rbx
    jge     .chol_s_done

    # idx1 = i*n + k
    movq    %r14, %rcx
    movq    %r15, %r8
    imulq   %r8, %rcx           # rcx = i*n
    addq    %rbx, %rcx          # rcx = i*n + k
    imulq   $8, %rcx
    addq    %r12, %rcx          # rcx = &A[i*n+k]

    movsd   (%rcx), %xmm3       # xmm3 = A[i*n+k]

    # idx2 = j*n + k
    movq    %r13, %r8
    movq    %r15, %r9
    imulq   %r9, %r8            # r8 = j*n
    addq    %rbx, %r8           # r8 = j*n + k
    imulq   $8, %r8
    addq    %r12, %r8           # r8 = &A[j*n+k]

    movsd   (%r8), %xmm4        # xmm4 = A[j*n+k]

    mulsd   %xmm4, %xmm3        # xmm3 = A[i*n+k] * A[j*n+k]
    subsd   %xmm3, %xmm2        # s -= A[i*n+k] * A[j*n+k]

    incq    %rbx
    jmp     .chol_s_inner

.chol_s_done:
    # A[i*n + j] = s / d
    divsd   %xmm1, %xmm2        # xmm2 = s / d
    movsd   %xmm2, (%rax)       # store back to A[i*n+j]

    incq    %r14
    jmp     .chol_i_loop

.chol_i_done:
    # next j
    incq    %r13
    jmp     .chol_outer

.chol_fail:
    # return j + 1
    leaq    1(%r13), %rax
    jmp     .chol_exit

.chol_done:
    # return 0
    xorq    %rax, %rax

.chol_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cholesky, .-cholesky
