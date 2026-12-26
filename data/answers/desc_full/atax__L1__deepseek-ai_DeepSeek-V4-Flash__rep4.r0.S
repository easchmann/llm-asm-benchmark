    .text
    .globl atax
    .type atax, @function

atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8, %rbx           # y
    movq    %r9, %r10           # tmp

    # zero y
    xorps   %xmm0, %xmm0
    xorl    %eax, %eax
L_zero_y:
    cmpq    %r13, %rax
    jge     L_zero_y_done
    movsd   %xmm0, (%rbx,%rax,8)
    incq    %rax
    jmp     L_zero_y
L_zero_y_done:

    # zero tmp
    xorl    %eax, %eax
L_zero_tmp:
    cmpq    %r12, %rax
    jge     L_zero_tmp_done
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     L_zero_tmp
L_zero_tmp_done:

    # main loop over i
    xorl    %r8d, %r8d          # i = 0
L_i_loop:
    cmpq    %r12, %r8
    jge     L_done

    # compute tmp[i] = sum_j A[i*n+j] * x[j]
    movq    %r8, %rax
    imulq   %r13, %rax          # rax = i*n
    leaq    (%r14,%rax,8), %r9  # A_row = A + i*n*8
    xorps   %xmm0, %xmm0
    xorl    %ecx, %ecx          # j = 0
L_j_tmp:
    cmpq    %r13, %rcx
    jge     L_tmp_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   (%r15,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     L_j_tmp
L_tmp_done:
    movq    %r10, %rdx
    movsd   %xmm0, (%rdx,%r8,8)      # tmp[i] = sum

    # update y: for j: y[j] += A[i][j] * tmp[i]
    movsd   (%rdx,%r8,8), %xmm0      # tmp[i]
    movq    %r8, %rax
    imulq   %r13, %rax               # rax = i*n
    xorl    %ecx, %ecx               # j = 0
L_j_y:
    cmpq    %r13, %rcx
    jge     L_y_done
    movsd   (%r14,%rax,8), %xmm1     # A[i][j]
    mulsd   %xmm0, %xmm1
    addsd   (%rbx,%rcx,8), %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)
    incq    %rcx
    incq    %rax                     # next column offset
    jmp     L_j_y
L_y_done:

    incq    %r8
    jmp     L_i_loop

L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
