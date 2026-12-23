    .text
    .globl cg
    .type cg, @function

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store arguments
    movq    %rdi, -24(%rbp)   # nx
    movq    %rsi, -32(%rbp)   # ny
    movq    %rdx, -40(%rbp)   # nz
    movq    %rcx, -48(%rbp)   # iters
    movq    %r8, -56(%rbp)    # b
    movq    %r9, -64(%rbp)    # x
    movq    16(%rbp), %rax
    movq    %rax, -72(%rbp)   # work

    # n = nx*ny*nz
    movq    -24(%rbp), %rax
    imulq   -32(%rbp), %rax
    imulq   -40(%rbp), %rax
    movq    %rax, -80(%rbp)   # n

    # Set up r, p, q pointers
    movq    -72(%rbp), %r12   # r = work
    movq    %r12, %r13
    addq    -80(%rbp), %r13   # p = work + n
    movq    %r12, %r14
    movq    -80(%rbp), %rax
    shlq    $1, %rax
    addq    %rax, %r14        # q = work + 2n

    # Call apply(x, q): args rdi=nx, rsi=ny, rdx=nz, rcx=x, r8=q
    movq    -24(%rbp), %rdi
    movq    -32(%rbp), %rsi
    movq    -40(%rbp), %rdx
    movq    -64(%rbp), %rcx
    movq    %r14, %r8
    call    apply_function

    # r[i] = b[i] - q[i]; p[i] = r[i]
    xorl    %eax, %eax
L_init_loop:
    cmpq    -80(%rbp), %rax
    jge     L_init_done
    movq    -56(%rbp), %rcx   # b
    movsd   (%rcx,%rax,8), %xmm0
    movq    %r14, %rcx        # q
    subsd   (%rcx,%rax,8), %xmm0
    movq    %r12, %rcx        # r
    movsd   %xmm0, (%rcx,%rax,8)
    movq    %r13, %rcx        # p
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     L_init_loop
L_init_done:

    # rr = dot(n, r, r)
    movq    -80(%rbp), %rdi
    movq    %r12, %rsi
    movq    %r12, %rdx
    call    dot_function
    movsd   %xmm0, -88(%rbp)  # rr

    # Main CG loop
    xorl    %ebx, %ebx        # it = 0
L_cg_loop:
    cmpq    -48(%rbp), %rbx
    jge     L_cg_done

    # apply(p, q): args rdi=nx, rsi=ny, rdx=nz, rcx=p, r8=q
    movq    -24(%rbp), %rdi
    movq    -32(%rbp), %rsi
    movq    -40(%rbp), %rdx
    movq    %r13, %rcx
    movq    %r14, %r8
    call    apply_function

    # alpha = rr / dot(p, q)
    movq    -80(%rbp), %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    call    dot_function
    movsd   -88(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -96(%rbp)  # alpha

    # x += alpha*p ; r -= alpha*q
    xorl    %eax, %eax
L_axpy_loop:
    cmpq    -80(%rbp), %rax
    jge     L_axpy_done
    movq    -64(%rbp), %rcx   # x
    movsd   (%rcx,%rax,8), %xmm0
    movq    %r13, %rcx        # p
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -96(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movq    -64(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)

    movq    %r12, %rcx        # r
    movsd   (%rcx,%rax,8), %xmm0
    movq    %r14, %rcx        # q
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -96(%rbp), %xmm2
    subsd   %xmm2, %xmm0
    movq    %r12, %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     L_axpy_loop
L_axpy_done:

    # rr_new = dot(r, r)
    movq    -80(%rbp), %rdi
    movq    %r12, %rsi
    movq    %r12, %rdx
    call    dot_function
    movsd   %xmm0, -104(%rbp) # rr_new

    # beta = rr_new / rr
    movsd   -104(%rbp), %xmm1
    divsd   -88(%rbp), %xmm1
    movsd   %xmm1, -112(%rbp) # beta

    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -88(%rbp)  # rr = rr_new

    # p = r + beta*p
    xorl    %eax, %eax
L_update_p:
    cmpq    -80(%rbp), %rax
    jge     L_update_done
    movq    %r12, %rcx        # r
    movsd   (%rcx,%rax,8), %xmm0
    movq    %r13, %rcx        # p
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -112(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     L_update_p
L_update_done:

    incq    %rbx
    jmp     L_cg_loop
L_cg_done:

    movsd   -88(%rbp), %xmm0  # return rr
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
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

    movq    %rdi, %r12        # nx
    movq    %rsi, %r13        # ny
    movq    %rdx, %r14        # nz
    movq    %rcx, %r15        # u
    movq    %r8, %rbx         # v

    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %r9         # ny*nz stride

    xorl    %r10d, %r10d      # i
L_i_loop:
    cmpq    %r12, %r10
    jge     L_i_done
    xorl    %r11d, %r11d      # j
L_j_loop:
    cmpq    %r13, %r11
    jge     L_j_done
    xorl    %r8d, %r8d        # k
L_k_loop:
    cmpq    %r14, %r8
    jge     L_k_done

    # c = (i*ny + j)*nz + k
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    movq    %rax, %rcx        # c

    movsd   (%r15,%rcx,8), %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0      # 6*u[c]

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
