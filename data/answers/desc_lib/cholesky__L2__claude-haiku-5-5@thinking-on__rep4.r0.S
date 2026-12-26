    .text
    .globl cholesky
    .type  cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Callee-saved registers used: r12, r13, r14 (saved/restored)
# Scratch: rax, rcx, r8-r11, xmm0-xmm2

cholesky:
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r8                 # r8  = n
    movq  %rsi, %r9                 # r9  = A
    leaq  (,%r8,8), %r10            # r10 = row stride in bytes (n*8)
    xorq  %r11, %r11                # r11 = j = 0

outer_j:
    cmpq  %r8, %r11
    jge   success

    # r12 = pointer to row j
    movq  %r11, %rax
    imulq %r10, %rax
    leaq  (%r9,%rax), %r12

    # xmm0 = A[j][j] - sum_{k<j} L[j][k]^2
    movsd (%r12,%r11,8), %xmm0
    xorq  %rcx, %rcx
diag_loop:
    cmpq  %r11, %rcx
    jge   diag_done
    movsd (%r12,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    incq  %rcx
    jmp   diag_loop
diag_done:
    # Require xmm0 > 0 (false for NaN, since unordered sets ZF=1)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja    pivot_ok

    # Not positive definite at leading (j+1) x (j+1) block
    leaq  1(%r11), %rax
    jmp   done

pivot_ok:
    sqrtsd %xmm0, %xmm0             # xmm0 = L[j][j]
    movsd %xmm0, (%r12,%r11,8)
    movapd %xmm0, %xmm2             # xmm2 = divisor, preserved in inner loops

    # for i = j+1 .. n-1
    leaq  1(%r11), %r13
i_loop:
    cmpq  %r8, %r13
    jge   i_done

    # r14 = pointer to row i
    movq  %r13, %rax
    imulq %r10, %rax
    leaq  (%r9,%rax), %r14

    # xmm0 = A[i][j] - sum_{k<j} L[i][k]*L[j][k]
    movsd (%r14,%r11,8), %xmm0
    xorq  %rcx, %rcx
off_loop:
    cmpq  %r11, %rcx
    jge   off_done
    movsd (%r14,%rcx,8), %xmm1
    mulsd (%r12,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    incq  %rcx
    jmp   off_loop
off_done:
    divsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%r11,8)

    incq  %r13
    jmp   i_loop
i_done:

    incq  %r11
    jmp   outer_j

success:
    xorq  %rax, %rax

done:
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
