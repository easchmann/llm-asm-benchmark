    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, -8(%rbp)      # nx
    movq    %rsi, -16(%rbp)     # ny
    movq    %rdx, -24(%rbp)     # nz
    movq    %rcx, -32(%rbp)     # iters
    movq    %r8, -40(%rbp)      # b
    movq    %r9, -48(%rbp)      # x
    movq    16(%rbp), %rax      # work
    movq    %rax, -56(%rbp)

    # total = nx*ny*nz
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, %r15          # total

    # work layout: r = work, p = work+total, q = work+2*total
    movq    -56(%rbp), %r12     # r
    movq    %r15, %rax
    leaq    (%r12,%rax,8), %r13 # p
    leaq    (%r13,%rax,8), %r14 # q

    # Step 1: compute q = A(x), using r as temporary
    xorl    %r10d, %r10d        # index
L_A_loop:
    cmpq    %r15, %r10
    jge     L_A_done

    # compute i,j,k
    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax     # ny*nz
    movq    %r10, %rdx
    xorl    %edx, %edx
    divq    %rax                # rax=i, rdx=rem
    movq    %rax, %r8           # i
    movq    %rdx, %rax
    xorl    %edx, %edx
    divq    -24(%rbp)           # rax=j, rdx=k
    movq    %rax, %r9           # j
    movq    %rdx, %r11          # k

    # base index = i*ny*nz + j*nz + k
    movq    %r8, %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, %rsi
    movq    %r9, %rax
    imulq   -24(%rbp), %rax
    addq    %rax, %rsi
    addq    %r11, %rsi

    # A(x) = 6*x - neighbours
    movq    -48(%rbp), %rbx     # x
    movsd   (%rbx,%rsi,8), %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm0, %xmm1
    addsd   %xmm0, %xmm1        # 3*x
    addsd   %xmm1, %xmm1        # 6*x

    # i-1
    cmpq    $0, %r8
    je      1f
    movq    %rsi, %rax
    movq    -8(%rbp), %rdx
    imulq   -16(%rbp), %rdx
    imulq   -24(%rbp), %rdx
    subq    %rdx, %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
1:
    # i+1
    movq    %r8, %rax
    incq    %rax
    cmpq    -8(%rbp), %rax
    jge     2f
    movq    %rsi, %rax
    movq    -8(%rbp), %rdx
    imulq   -16(%rbp), %rdx
    imulq   -24(%rbp), %rdx
    addq    %rdx, %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
2:
    # j-1
    cmpq    $0, %r9
    je      3f
    movq    %rsi, %rax
    subq    -24(%rbp), %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
3:
    # j+1
    movq    %r9, %rax
    incq    %rax
    cmpq    -16(%rbp), %rax
    jge     4f
    movq    %rsi, %rax
    addq    -24(%rbp), %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
4:
    # k-1
    cmpq    $0, %r11
    je      5f
    movq    %rsi, %rax
    decq    %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
5:
    # k+1
    movq    %r11, %rax
    incq    %rax
    cmpq    -24(%rbp), %rax
    jge     6f
    movq    %rsi, %rax
    incq    %rax
    movsd   (%rbx,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
6:
    movsd   %xmm0, (%r14,%r10,8)
    incq    %r10
    jmp     L_A_loop
L_A_done:

    # r = b - q
    movq    -40(%rbp), %rbx     # b
    xorl    %r10d, %r10d
L_r_loop:
    cmpq    %r15, %r10
    jge     L_r_done
    movsd   (%rbx,%r10,8), %xmm0
    movsd   (%r14,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r10,8)
    incq    %r10
    jmp     L_r_loop
L_r_done:

    # p = r
    xorl    %r10d, %r10d
L_p_loop:
    cmpq    %r15, %r10
    jge     L_p_done
    movsd   (%r12,%r10,8), %xmm0
    movsd   %xmm0, (%r13,%r10,8)
    incq    %r10
    jmp     L_p_loop
L_p_done:

    # rr = r.r
    xorpd   %xmm10, %xmm10
    xorl    %r10d, %r10d
L_rr_loop:
    cmpq    %r15, %r10
    jge     L_rr_done
    movsd   (%r12,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm10
    incq    %r10
    jmp     L_rr_loop
L_rr_done:

    # iteration loop
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    jle     L_done
    movq    %rax, -64(%rbp)     # store iters locally

L_iter:
    # q = A(p)
    xorl    %r10d, %r10d
L_Ap_loop:
    cmpq    %r15, %r10
    jge     L_Ap_done

    # compute i,j,k
    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %r10, %rdx
    xorl    %edx, %edx
    divq    %rax
    movq    %rax, %r8
    movq    %rdx, %rax
    xorl    %edx, %edx
    divq    -24(%rbp)
    movq    %rax, %r9
    movq    %rdx, %r11

    # base index
    movq    %r8, %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, %rsi
    movq    %r9, %rax
    imulq   -24(%rbp), %rax
    addq    %rax, %rsi
    addq    %r11, %rsi

    movsd   (%r13,%rsi,8), %xmm0
    addsd   %xmm0, %xmm0
    movapd  %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1

    # neighbours (same as before, but using p)
    cmpq    $0, %r8
    je      7f
    movq    %rsi, %rax
    movq    -8(%rbp), %rdx
    imulq   -16(%rbp), %rdx
    imulq   -24(%rbp), %rdx
    subq    %rdx, %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
7:
    movq    %r8, %rax
    incq    %rax
    cmpq    -8(%rbp), %rax
    jge     8f
    movq    %rsi, %rax
    movq    -8(%rbp), %rdx
    imulq   -16(%rbp), %rdx
    imulq   -24(%rbp), %rdx
    addq    %rdx, %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
8:
    cmpq    $0, %r9
    je      9f
    movq    %rsi, %rax
    subq    -24(%rbp), %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
9:
    movq    %r9, %rax
    incq    %rax
    cmpq    -16(%rbp), %rax
    jge     10f
    movq    %rsi, %rax
    addq    -24(%rbp), %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
10:
    cmpq    $0, %r11
    je      11f
    movq    %rsi, %rax
    decq    %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
11:
    movq    %r11, %rax
    incq    %rax
    cmpq    -24(%rbp), %rax
    jge     12f
    movq    %rsi, %rax
    incq    %rax
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm2, %xmm0
12:
    movsd   %xmm0, (%r14,%r10,8)
    incq    %r10
    jmp     L_Ap_loop
L_Ap_done:

    # p.q
    xorpd   %xmm11, %xmm11
    xorl    %r10d, %r10d
L_pq_loop:
    cmpq    %r15, %r10
    jge     L_pq_done
    movsd   (%r13,%r10,8), %xmm0
    movsd   (%r14,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm11
    incq    %r10
    jmp     L_pq_loop
L_pq_done:

    # alpha = rr / (p.q)
    movsd   %xmm10, %xmm0
    divsd   %xmm11, %xmm0

    # x += alpha*p
    movq    -48(%rbp), %rbx
    xorl    %r10d, %r10d
L_x_loop:
    cmpq    %r15, %r10
    jge     L_x_done
    movsd   (%rbx,%r10,8), %xmm1
    movsd   (%r13,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%r10,8)
    incq    %r10
    jmp     L_x_loop
L_x_done:

    # r -= alpha*q
    xorl    %r10d, %r10d
L_r2_loop:
    cmpq    %r15, %r10
    jge     L_r2_done
    movsd   (%r14,%r10,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r12,%r10,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12,%r10,8)
    incq    %r10
    jmp     L_r2_loop
L_r2_done:

    # rr_new = r.r
    xorpd   %xmm12, %xmm12
    xorl    %r10d, %r10d
L_rr2_loop:
    cmpq    %r15, %r10
    jge     L_rr2_done
    movsd   (%r12,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm12
    incq    %r10
    jmp     L_rr2_loop
L_rr2_done:

    # beta = rr_new / rr
    movsd   %xmm12, %xmm0
    divsd   %xmm10, %xmm0

    # p = r + beta*p
    xorl    %r10d, %r10d
L_p2_loop:
    cmpq    %r15, %r10
    jge     L_p2_done
    movsd   (%r12,%r10,8), %xmm1
    movsd   (%r13,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13,%r10,8)
    incq    %r10
    jmp     L_p2_loop
L_p2_done:

    movsd   %xmm12, %xmm10      # rr = rr_new

    movq    -64(%rbp), %rax
    decq    %rax
    movq    %rax, -64(%rbp)
    testq   %rax, %rax
    jnz     L_iter

L_done:
    movsd   %xmm10, %xmm0       # return rr

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg
