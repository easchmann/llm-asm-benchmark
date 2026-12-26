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
    subq    $40, %rsp

    movq    %rdi, %r12          # nx
    movq    %rsi, %r13          # ny
    movq    %rdx, %r14          # nz
    movq    %rcx, %r15          # iters
    movq    %r8, %rbx           # b
    movq    %r9, -8(%rbp)       # x
    movq    16(%rbp), %rax      # work
    movq    %rax, -16(%rbp)

    # total = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -24(%rbp)     # total

    # work layout:
    # r   = work
    # p   = work + total
    # q   = work + 2*total
    movq    -16(%rbp), %rsi     # r = work
    movq    %rsi, -32(%rbp)     # save r
    movq    -24(%rbp), %rax
    leaq    (%rsi,%rax,8), %rdi # p = r + total
    movq    %rdi, -40(%rbp)     # save p
    leaq    (%rdi,%rax,8), %r9  # q = p + total
    movq    %r9, -48(%rbp)      # save q

    # Step 1: compute q = A(x), using r as temp
    xorl    %ecx, %ecx          # index = 0
L_A_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_A_done
    # compute i,j,k from index rcx
    movq    %r13, %rax
    imulq   %r14, %rax          # ny*nz
    movq    %rcx, %rdx
    xorl    %edx, %edx
    divq    %rax                # rax = i, rdx = rem
    movq    %rax, %r10          # i
    movq    %rdx, %rax
    xorl    %edx, %edx
    divq    %r14                # rax = j, rdx = k
    movq    %rax, %r11          # j
    movq    %rdx, %r8           # k

    # compute base index = i*ny*nz + j*nz + k
    movq    %r10, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %rsi
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rax, %rsi
    addq    %r8, %rsi           # rsi = index

    # A(u)[i,j,k] = 6*u - neighbours
    movq    -8(%rbp), %r13      # x
    movsd   (%r13,%rsi,8), %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0        # 6*x

    # i-1
    cmpq    $0, %r10
    je      skip_im
    movq    %rsi, %rax
    movq    %r12, %rdx
    imulq   %r13, %rdx
    imulq   %r14, %rdx
    subq    %rdx, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_im:
    # i+1
    movq    %r10, %rax
    incq    %rax
    cmpq    %r12, %rax
    jge     skip_ip
    movq    %rsi, %rax
    movq    %r12, %rdx
    imulq   %r13, %rdx
    imulq   %r14, %rdx
    addq    %rdx, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_ip:
    # j-1
    cmpq    $0, %r11
    je      skip_jm
    movq    %rsi, %rax
    subq    %r14, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_jm:
    # j+1
    movq    %r11, %rax
    incq    %rax
    cmpq    %r13, %rax
    jge     skip_jp
    movq    %rsi, %rax
    addq    %r14, %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_jp:
    # k-1
    cmpq    $0, %r8
    je      skip_km
    movq    %rsi, %rax
    decq    %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_km:
    # k+1
    movq    %r8, %rax
    incq    %rax
    cmpq    %r14, %rax
    jge     skip_kp
    movq    %rsi, %rax
    incq    %rax
    movsd   (%r13,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_kp:

    # q[index] = A(x)
    movq    -48(%rbp), %rax
    movsd   %xmm0, (%rax,%rcx,8)

    incq    %rcx
    jmp     L_A_loop
L_A_done:

    # r = b - q
    movq    -32(%rbp), %r8
    xorl    %ecx, %ecx
L_r_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_r_done
    movsd   (%rbx,%rcx,8), %xmm0
    movq    -48(%rbp), %rax
    movsd   (%rax,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     L_r_loop
L_r_done:

    # p = r
    movq    -40(%rbp), %rdi
    xorl    %ecx, %ecx
L_p_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_p_done
    movsd   (%r8,%rcx,8), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     L_p_loop
L_p_done:

    # rr = r.r
    xorpd   %xmm10, %xmm10
    xorl    %ecx, %ecx
L_rr_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_rr_done
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm10
    incq    %rcx
    jmp     L_rr_loop
L_rr_done:

    # iteration loop
    testq   %r15, %r15
    jle     L_done

L_iter:
    # q = A(p)
    movq    -48(%rbp), %r9
    xorl    %ecx, %ecx
L_Ap_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_Ap_done
    # compute i,j,k
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rcx, %rdx
    xorl    %edx, %edx
    divq    %rax                # rax = i, rdx = rem
    movq    %rax, %r10          # i
    movq    %rdx, %rax
    xorl    %edx, %edx
    divq    %r14                # rax = j, rdx = k
    movq    %rax, %r11          # j
    movq    %rdx, %r8           # k

    # index
    movq    %r10, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %rsi
    movq    %r11, %rax
    imulq   %r14, %rax
    addq    %rax, %rsi
    addq    %r8, %rsi

    movq    -40(%rbp), %rdi
    movsd   (%rdi,%rsi,8), %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0

    # neighbours
    cmpq    $0, %r10
    je      skip_im2
    movq    %rsi, %rax
    movq    %r12, %rdx
    imulq   %r13, %rdx
    imulq   %r14, %rdx
    subq    %rdx, %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_im2:
    movq    %r10, %rax
    incq    %rax
    cmpq    %r12, %rax
    jge     skip_ip2
    movq    %rsi, %rax
    movq    %r12, %rdx
    imulq   %r13, %rdx
    imulq   %r14, %rdx
    addq    %rdx, %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_ip2:
    cmpq    $0, %r11
    je      skip_jm2
    movq    %rsi, %rax
    subq    %r14, %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_jm2:
    movq    %r11, %rax
    incq    %rax
    cmpq    %r13, %rax
    jge     skip_jp2
    movq    %rsi, %rax
    addq    %r14, %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_jp2:
    cmpq    $0, %r8
    je      skip_km2
    movq    %rsi, %rax
    decq    %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_km2:
    movq    %r8, %rax
    incq    %rax
    cmpq    %r14, %rax
    jge     skip_kp2
    movq    %rsi, %rax
    incq    %rax
    movsd   (%rdi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
skip_kp2:

    movsd   %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     L_Ap_loop
L_Ap_done:

    # p.q
    movq    -40(%rbp), %rdi
    xorpd   %xmm11, %xmm11
    xorl    %ecx, %ecx
L_pq_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_pq_done
    movsd   (%rdi,%rcx,8), %xmm0
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm11
    incq    %rcx
    jmp     L_pq_loop
L_pq_done:

    # alpha = rr / (p.q)
    movsd   %xmm10, %xmm0
    divsd   %xmm11, %xmm0       # alpha in xmm0

    # x = x + alpha*p
    movq    -8(%rbp), %rax
    xorl    %ecx, %ecx
L_x_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_x_done
    movsd   (%rax,%rcx,8), %xmm1
    movsd   (%rdi,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rax,%rcx,8)
    incq    %rcx
    jmp     L_x_loop
L_x_done:

    # r = r - alpha*q
    movq    -32(%rbp), %r8
    xorl    %ecx, %ecx
L_r2_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_r2_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r8,%rcx,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rcx,8)
    incq    %rcx
    jmp     L_r2_loop
L_r2_done:

    # rr_new = r.r
    xorpd   %xmm12, %xmm12
    xorl    %ecx, %ecx
L_rr2_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_rr2_done
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm12
    incq    %rcx
    jmp     L_rr2_loop
L_rr2_done:

    # beta = rr_new / rr
    movsd   %xmm12, %xmm0
    divsd   %xmm10, %xmm0       # beta

    # p = r + beta*p
    movq    -40(%rbp), %rdi
    xorl    %ecx, %ecx
L_p2_loop:
    cmpq    -24(%rbp), %rcx
    jge     L_p2_done
    movsd   (%r8,%rcx,8), %xmm1
    movsd   (%rdi,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    jmp     L_p2_loop
L_p2_done:

    movsd   %xmm12, %xmm10      # rr = rr_new
    decq    %r15
    jnz     L_iter

L_done:
    movsd   %xmm10, %xmm0       # return rr

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size cg, .-cg
