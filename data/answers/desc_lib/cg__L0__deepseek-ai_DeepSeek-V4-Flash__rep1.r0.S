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

    # Arguments:
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters,
    # r8 = b, r9 = x, 16(%rbp) = work

    movq    %rdi, %r12        # r12 = nx
    movq    %rsi, %r13        # r13 = ny
    movq    %rdx, %r14        # r14 = nz
    movq    %rcx, %r15        # r15 = iters
    movq    %r8, %rbx         # rbx = b
    movq    %r9, %r10         # r10 = x
    movq    16(%rbp), %r11    # r11 = work

    # n = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)   # store n

    # r = work, p = work+n, q = work+2n
    movq    %r11, %rcx       # r = work
    movq    %r11, %rdx
    addq    -8(%rbp), %rdx   # p = work+n
    movq    %r11, %rsi
    imulq   $2, -8(%rbp), %rax
    addq    %rax, %rsi       # q = work+2n

    # Call apply(x, q)
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    %r10, %rcx       # u = x
    movq    %rsi, %r8        # v = q
    call    apply_function

    # r[i] = b[i] - q[i]; p[i] = r[i]
    xorl    %eax, %eax
L_init_loop:
    cmpq    -8(%rbp), %rax
    jge     L_init_done
    movsd   (%rbx,%rax,8), %xmm0
    movsd   (%rsi,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     L_init_loop
L_init_done:

    # rr = dot(n, r, r)
    movq    %rcx, %rdi
    movq    %rcx, %rsi
    movq    -8(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, %xmm12    # rr

    # Main CG loop
    xorl    %ebx, %ebx      # it = 0
L_cg_loop:
    cmpq    %r15, %rbx
    jge     L_cg_done

    # apply(p, q)
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    %rdx, %rcx       # u = p
    movq    %rsi, %r8        # v = q
    call    apply_function

    # alpha = rr / dot(p, q)
    movq    %rcx, %rdi       # p
    movq    %rsi, %rsi       # q
    movq    -8(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, %xmm13    # dot_pq
    movsd   %xmm12, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, %xmm14    # alpha

    # x += alpha*p ; r -= alpha*q
    xorl    %eax, %eax
L_axpy_loop:
    cmpq    -8(%rbp), %rax
    jge     L_axpy_done
    movsd   (%r10,%rax,8), %xmm0
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)

    movsd   (%rcx,%rax,8), %xmm0
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     L_axpy_loop
L_axpy_done:

    # rr_new = dot(r, r)
    movq    %rcx, %rdi
    movq    %rcx, %rsi
    movq    -8(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, %xmm13    # rr_new

    # beta = rr_new / rr
    divsd   %xmm12, %xmm0
    movsd   %xmm0, %xmm15    # beta

    movsd   %xmm13, %xmm12   # rr = rr_new

    # p = r + beta*p
    xorl    %eax, %eax
L_update_p:
    cmpq    -8(%rbp), %rax
    jge     L_update_done
    movsd   (%rcx,%rax,8), %xmm0    # r[i]
    movsd   (%rdx,%rax,8), %xmm1    # p[i]
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     L_update_p
L_update_done:

    incq    %rbx
    jmp     L_cg_loop
L_cg_done:

    movsd   %xmm12, %xmm0   # return rr

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret


# Helper: apply(nx,ny,nz,u,v)
# rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
apply_function:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15      # u
    movq    %r8, %rbx       # v

    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %r9       # ny*nz stride

    xorl    %r10d, %r10d    # i
L_i_loop:
    cmpq    %r12, %r10
    jge     L_i_done
    xorl    %r11d, %r11d    # j
L_j_loop:
    cmpq    %r13, %r11
    jge     L_j_done
    xorl    %r8d, %r8d      # k
L_k_loop:
    cmpq    %r14, %r8
    jge     L_k_done

    # c = (i*ny + j)*nz + k
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    movq    %rax, %rcx      # c

    movsd   (%r15,%rcx,8), %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0    # 6*u[c]

    # i>0
    testq   %r10, %r10
    jle     L_skip_i_prev
    movq    %rcx, %rax
    subq    %r9, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_i_prev:

    # i<nx-1
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     L_skip_i_next
    movq    %rcx, %rax
    addq    %r9, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_i_next:

    # j>0
    testq   %r11, %r11
    jle     L_skip_j_prev
    movq    %rcx, %rax
    subq    %r14, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_j_prev:

    # j<ny-1
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r11
    jge     L_skip_j_next
    movq    %rcx, %rax
    addq    %r14, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_j_next:

    # k>0
    testq   %r8, %r8
    jle     L_skip_k_prev
    movq    %rcx, %rax
    decq    %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_k_prev:

    # k<nz-1
    movq    %r14, %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     L_skip_k_next
    movq    %rcx, %rax
    incq    %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
L_skip_k_next:

    movsd   %xmm0, (%rbx,%rcx,8)

    incq    %r8
    jmp     L_k_loop
L_k_done:
    incq    %r11
    jmp     L_j_loop
L_j_done:
    incq    %r10
    jmp     L_i_loop
L_i_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Helper: dot(n, a, b) -> xmm0
# rdi=n, rsi=a, rdx=b
dot_function:
    pushq   %rbp
    movq    %rsp, %rbp
    pxor    %xmm0, %xmm0
    xorl    %eax, %eax
L_dot_loop:
    cmpq    %rdi, %rax
    jge     L_dot_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     L_dot_loop
L_dot_done:
    popq    %rbp
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
