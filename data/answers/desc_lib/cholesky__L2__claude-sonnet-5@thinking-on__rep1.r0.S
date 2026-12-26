    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    # rdi = n, rsi = A
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12      # r12 = n
    mov  %rsi, %r13      # r13 = A pointer

    xor  %r14, %r14      # r14 = i = 0

outer_loop:
    cmp  %r12, %r14
    jge  done_ok

    xor  %r15, %r15      # r15 = j = 0

inner_loop:
    cmp  %r14, %r15
    jg   inner_done      # while j <= i

    # addr_ij = A + (i*n + j)*8
    mov  %r14, %rax
    imul %r12, %rax
    add  %r15, %rax
    lea  (%r13,%rax,8), %r9
    movsd (%r9), %xmm0   # sum = A[i][j]

    xor  %rbx, %rbx      # k = 0

k_loop:
    cmp  %r15, %rbx
    jge  k_done

    # addr_ik = A + (i*n + k)*8
    mov  %r14, %rax
    imul %r12, %rax
    add  %rbx, %rax
    lea  (%r13,%rax,8), %r10
    movsd (%r10), %xmm1

    # addr_jk = A + (j*n + k)*8
    mov  %r15, %rax
    imul %r12, %rax
    add  %rbx, %rax
    lea  (%r13,%rax,8), %r11
    movsd (%r11), %xmm2

    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0

    inc  %rbx
    jmp  k_loop

k_done:
    cmp  %r14, %r15
    je   diag_case

    # off-diagonal: A[i][j] = sum / A[j][j]
    mov  %r15, %rax
    imul %r12, %rax
    add  %r15, %rax
    lea  (%r13,%rax,8), %r10   # addr of A[j][j]
    movsd (%r10), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%r9)
    jmp  inner_next

diag_case:
    pxor %xmm2, %xmm2
    ucomisd %xmm2, %xmm0      # compare sum vs 0.0
    jbe  fail                 # sum <= 0 (or NaN) -> not positive definite
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r9)

inner_next:
    inc  %r15
    jmp  inner_loop

inner_done:
    inc  %r14
    jmp  outer_loop

done_ok:
    xor  %rax, %rax
    jmp  epilogue

fail:
    lea  1(%r14), %rax

epilogue:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size cholesky, .-cholesky
