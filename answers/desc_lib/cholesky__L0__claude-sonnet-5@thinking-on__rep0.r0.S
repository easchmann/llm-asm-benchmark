    .globl cholesky
    .text
cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r8        # r8 = n
    mov  %rsi, %r9        # r9 = A
    xor  %rbx, %rbx       # rbx = j = 0
    lea  (,%r8,8), %r15   # r15 = n*8 (row stride in bytes)

outer_loop:
    cmp  %r8, %rbx
    jge  success

    # row_j_base (r10) = A + j*rowstride
    mov  %rbx, %r10
    imul %r15, %r10
    add  %r9, %r10

    # r11 = j*8 (byte offset of column j)
    mov  %rbx, %r11
    shl  $3, %r11

    # d = A[j*n + j]
    movsd (%r10,%r11), %xmm0

    xor  %r14, %r14       # k = 0
k_loop1:
    cmp  %rbx, %r14
    jge  k_done1
    mov  %r14, %rcx
    shl  $3, %rcx
    movsd (%r10,%rcx), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    inc  %r14
    jmp  k_loop1
k_done1:

    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0   # compare d (xmm0) with 0.0
    jbe  fail             # if !(d > 0.0) (includes NaN) -> fail

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r10,%r11)   # A[j*n+j] = d

    mov  %rbx, %r12
    inc  %r12             # i = j+1
i_loop:
    cmp  %r8, %r12
    jge  i_done

    # row_i_base (r13) = A + i*rowstride
    mov  %r12, %r13
    imul %r15, %r13
    add  %r9, %r13

    # s = A[i*n + j]
    movsd (%r13,%r11), %xmm2

    xor  %r14, %r14       # k = 0
k_loop2:
    cmp  %rbx, %r14
    jge  k_done2
    mov  %r14, %rcx
    shl  $3, %rcx
    movsd (%r13,%rcx), %xmm1   # A[i*n+k]
    movsd (%r10,%rcx), %xmm3   # A[j*n+k]
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm2
    inc  %r14
    jmp  k_loop2
k_done2:

    divsd %xmm0, %xmm2
    movsd %xmm2, (%r13,%r11)   # A[i*n+j] = s/d

    inc  %r12
    jmp  i_loop

i_done:
    inc  %rbx
    jmp  outer_loop

success:
    xor  %rax, %rax
    jmp  epilogue

fail:
    lea  1(%rbx), %rax

epilogue:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
