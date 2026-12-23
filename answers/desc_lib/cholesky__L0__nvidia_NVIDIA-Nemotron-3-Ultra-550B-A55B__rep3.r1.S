.globl cholesky
.type cholesky, @function
.section .text
cholesky:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A (base pointer)
    xorq    %r14, %r14        # r14 = j = 0

outer_loop:
    cmpq    %r14, %r12
    jge     success

    # row_j = A + j * n * 8
    movq    %r14, %rax
    imulq   %r12, %rax        # rax = j * n
    leaq    (%r13,%rax,8), %rdi   # rdi = row_j pointer

    # d = row_j[j]
    movsd   (%rdi,%r14,8), %xmm1

    # Subtract sum_{k=0}^{j-1} row_j[k]^2
    testq   %r14, %r14
    jz      after_subtract_loop

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator for squares
    movq    %r14, %rcx
    shrq    $2, %rcx                  # rcx = j/4
    testq   %rcx, %rcx
    jz      scalar_subtract

    xorq    %rbx, %rbx
vector_subtract_loop:
    vmovupd (%rdi,%rbx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rbx
    decq    %rcx
    jnz     vector_subtract_loop

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    subsd   %xmm0, %xmm1

scalar_subtract:
    cmpq    %rbx, %r14
    jbe     after_subtract_loop
scalar_subtract_loop:
    movsd   (%rdi,%rbx,8), %xmm2
    mulsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm1
    incq    %rbx
    cmpq    %rbx, %r14
    jg      scalar_subtract_loop

after_subtract_loop:
    # Check if d > 0
    xorpd   %xmm0, %xmm0
    ucomisd %xmm1, %xmm0
    jbe     not_positive_definite

    # d = sqrt(d)
    vsqrtsd %xmm1, %xmm1, %xmm1

    # Store d back to diagonal
    movsd   %xmm1, (%rdi,%r14,8)

    # Loop i = j+1 .. n-1
    movq    %r14, %r15
    incq    %r15
    cmpq    %r15, %r12
    jge     next_j

i_loop:
    # row_i = A + i * n * 8
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rsi   # rsi = row_i pointer

    # s = row_i[j]
    movsd   (%rsi,%r14,8), %xmm0

    # Subtract dot product row_i[0..j-1] * row_j[0..j-1]
    testq   %r14, %r14
    jz      after_dot

    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r14, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      scalar_dot

    xorq    %rbx, %rbx
vector_dot_loop:
    vmovupd (%rdi,%rbx,8), %ymm4
    vmovupd (%rsi,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rbx
    decq    %rcx
    jnz     vector_dot_loop

    # Horizontal sum of ymm3 -> xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    subsd   %xmm3, %xmm0

scalar_dot:
    cmpq    %rbx, %r14
    jbe     after_dot
scalar_dot_loop:
    movsd   (%rdi,%rbx,8), %xmm4
    movsd   (%rsi,%rbx,8), %xmm5
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm0
    incq    %rbx
    cmpq    %rbx, %r14
    jg      scalar_dot_loop

after_dot:
    # s = s / d
    divsd   %xmm1, %xmm0

    # Store s to row_i[j]
    movsd   %xmm0, (%rsi,%r14,8)

    incq    %r15
    cmpq    %r15, %r12
    jl      i_loop

next_j:
    incq    %r14
    jmp     outer_loop

not_positive_definite:
    movq    %r14, %rax
    incq    %rax
    jmp     cleanup

success:
    xorq    %rax, %rax

cleanup:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
