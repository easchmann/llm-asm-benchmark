.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Args:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rcx, %r14        # r14 = A
    movq    %r8,  %r15        # r15 = B

    # Save alpha on stack (xmm0 is caller-saved, we need it across the whole function)
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)     # [rsp] = alpha

    # i = 0
    xorl    %eax, %eax        # rax = i

.i_loop:
    cmpq    %rax, %r12        # i >= m?
    jge     .done

    # rbx = pointer to B[i][0] = B + i * n * 8
    movq    %rax, %rcx        # rcx = i
    imulq   %r13, %rcx        # rcx = i * n
    leaq    (%r15, %rcx, 8), %rbx   # rbx = &B[i][0]

    # k = i + 1
    leaq    1(%rax), %r11     # r11 = k

.k_loop:
    cmpq    %r12, %r11        # k >= m?
    jge     .next_i

    # Load A[k][i] = *(A + (k*m + i) * 8)
    movq    %r11, %rcx        # rcx = k
    imulq   %r12, %rcx        # rcx = k * m
    addq    %rax, %rcx        # rcx = k * m + i
    movsd   (%r14, %rcx, 8), %xmm5   # xmm5 = A[k][i]

    # Now for each j in 0..n-1:
    #   B[i][j] += alpha * A[k][i] * B[k][j]
    #
    # B[k][j] is at B + (k*n + j) * 8
    # We can compute &B[k][0] = B + k*n*8
    movq    %r11, %rcx        # rcx = k
    imulq   %r13, %rcx        # rcx = k * n
    leaq    (%r15, %rcx, 8), %r10   # r10 = &B[k][0]

    # j = 0
    xorl    %edx, %edx        # edx = j

.j_loop:
    cmpq    %r13, %rdx        # j >= n?
    jge     .k_next

    # B[i][j] is at rbx + j*8
    # B[k][j] is at r10 + j*8
    # Compute: B[i][j] += alpha * A[k][i] * B[k][j]
    # = B[i][j] += (alpha * A[k][i]) * B[k][j]

    # tmp = alpha * A[k][i]
    movsd   (%rsp), %xmm6
    mulsd   %xmm5, %xmm6      # xmm6 = alpha * A[k][i]

    # B[i][j] += xmm6 * B[k][j]
    movsd   (%r10, %rdx, 8), %xmm7   # xmm7 = B[k][j]
    mulsd   %xmm6, %xmm7              # xmm7 = alpha * A[k][i] * B[k][j]
    movsd   (%rbx, %rdx, 8), %xmm8    # xmm8 = B[i][j]
    addsd   %xmm7, %xmm8              # xmm8 = B[i][j] + ...
    movsd   %xmm8, (%rbx, %rdx, 8)    # B[i][j] = xmm8

    addl    $1, %edx          # j++
    jmp     .j_loop

.k_next:
    leaq    1(%r11), %r11     # k++
    jmp     .k_loop

.next_i:
    addq    $1, %rax          # i++
    jmp     .i_loop

.done:
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size trmm, .-trmm
