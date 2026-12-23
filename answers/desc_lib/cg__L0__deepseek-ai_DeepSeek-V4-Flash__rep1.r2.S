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
    subq    $80, %rsp

    # Save arguments in callee-saved registers
    movq    %rdi, %r12        # nx
    movq    %rsi, %r13        # ny
    movq    %rdx, %r14        # nz
    movq    %rcx, %r15        # iters
    movq    %r8, %rbx         # b
    movq    %r9, -8(%rbp)     # x (stack, but keep in r9? use local)
    movq    16(%rbp), %rax
    movq    %rax, -16(%rbp)   # work

    # n = nx*ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -24(%rbp)   # n

    # r = work, p = work+n, q = work+2n
    movq    -16(%rbp), %rdi   # work
    movq    %rdi, -32(%rbp)   # r
    movq    %rdi, %rax
    addq    -24(%rbp), %rax
    movq    %rax, -40(%rbp)   # p
    movq    %rdi, %rax
    movq    -24(%rbp), %rcx
    shlq    $1, %rcx
    addq    %rcx, %rax
    movq    %rax, -48(%rbp)   # q

    # apply(nx,ny,nz, x, q)
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    -8(%rbp), %rcx    # x
    movq    -48(%rbp), %r8    # q
    call    apply_function

    # r[i] = b[i] - q[i]; p[i] = r[i]
    xorl    %eax, %eax
.Linit_loop:
    cmpq    -24(%rbp), %rax
    jge     .Linit_done
    movq    %rbx, %rcx        # b
    movsd   (%rcx,%rax,8), %xmm0
    movq    -48(%rbp), %rcx   # q
    subsd   (%rcx,%rax,8), %xmm0
    movq    -32(%rbp), %rcx   # r
    movsd   %xmm0, (%rcx,%rax,8)
    movq    -40(%rbp), %rcx   # p
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Linit_loop
.Linit_done:

    # rr = dot(n, r, r)
    movq    -24(%rbp), %rdi
    movq    -32(%rbp), %rsi
    movq    -32(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, -56(%rbp)  # rr

    # Main CG loop
    xorl    %ebx, %ebx        # it = 0 (reuse rbx after saving b? we saved b in rbx but we can use another reg? better: keep b in stack)
    # Actually we need bx for loop counter, but b is in rbx. Save b differently.
    # Let's move b to a stack slot.
    movq    %rbx, -64(%rbp)   # save b again
    xorl    %ebx, %ebx        # it = 0

.Lcg_loop:
    cmpq    %r15, %rbx
    jge     .Lcg_done

    # apply(p, q)
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    movq    -40(%rbp), %rcx   # p
    movq    -48(%rbp), %r8    # q
    call    apply_function

    # alpha = rr / dot(p, q)
    movq    -24(%rbp), %rdi
    movq    -40(%rbp), %rsi
    movq    -48(%rbp), %rdx
    call    dot_function
    movsd   -56(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -72(%rbp)  # alpha

    # x += alpha*p ; r -= alpha*q
    xorl    %eax, %eax
.Laxpy_loop:
    cmpq    -24(%rbp), %rax
    jge     .Laxpy_done
    movq    -8(%rbp), %rcx    # x
    movsd   (%rcx,%rax,8), %xmm0
    movq    -40(%rbp), %rcx   # p
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -72(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movq    -8(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)

    movq    -32(%rbp), %rcx   # r
    movsd   (%rcx,%rax,8), %xmm0
    movq    -48(%rbp), %rcx   # q
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -72(%rbp), %xmm2
    subsd   %xmm2, %xmm0
    movq    -32(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Laxpy_loop
.Laxpy_done:

    # rr_new = dot(r, r)
    movq    -24(%rbp), %rdi
    movq    -32(%rbp), %rsi
    movq    -32(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, -80(%rbp)  # rr_new

    # beta = rr_new / rr
    movsd   -80(%rbp), %xmm1
    divsd   -56(%rbp), %xmm1
    movsd   %xmm1, -88(%rbp)  # beta

    movsd   -80(%rbp), %xmm0
    movsd   %xmm0, -56(%rbp)  # rr = rr_new

    # p = r + beta*p
    xorl    %eax, %eax
.Lupdate_p:
    cmpq    -24(%rbp), %rax
    jge     .Lupdate_done
    movq    -32(%rbp), %rcx   # r
    movsd   (%rcx,%rax,8), %xmm0
    movq    -40(%rbp), %rcx   # p
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   -88(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lupdate_p
.Lupdate_done:

    incq    %rbx
    jmp     .Lcg_loop
.Lcg_done:

    movsd   -56(%rbp), %xmm0  # return rr
    addq    $80, %rsp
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

    movq    %rdi, %r12        # nx
    movq    %rsi, %r13        # ny
    movq    %rdx, %r14        # nz
    movq    %rcx, %r15        # u
    movq    %r8, %rbx         # v

    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -8(%rbp)    # ny*nz stride

    xorl    %r10d, %r10d      # i
.Li_loop:
    cmpq    %r12, %r10
    jge     .Li_done
    xorl    %r11d, %r11d      # j
.Lj_loop:
    cmpq    %r13, %r11
    jge     .Lj_done
    xorl    %r8d, %r8d        # k
.Lk_loop:
    cmpq    %r14, %r8
    jge     .Lk_done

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
    jle     .Lskip_i_prev
    movq    %rcx, %rax
    subq    -8(%rbp), %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_prev:

    # i<nx-1
    movq    %r12, %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .Lskip_i_next
    movq    %rcx, %rax
    addq    -8(%rbp), %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_next:

    # j>0
    testq   %r11, %r11
    jle     .Lskip_j_prev
    movq    %rcx, %rax
    subq    %r14, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_prev:

    # j<ny-1
    movq    %r13, %rax
    decq    %rax
    cmpq    %rax, %r11
    jge     .Lskip_j_next
    movq    %rcx, %rax
    addq    %r14, %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_next:

    # k>0
    testq   %r8, %r8
    jle     .Lskip_k_prev
    movq    %rcx, %rax
    decq    %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_prev:

    # k<nz-1
    movq    %r14, %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     .Lskip_k_next
    movq    %rcx, %rax
    incq    %rax
    movsd   (%r15,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_next:

    movsd   %xmm0, (%rbx,%rcx,8)

    incq    %r8
    jmp     .Lk_loop
.Lk_done:
    incq    %r11
    jmp     .Lj_loop
.Lj_done:
    incq    %r10
    jmp     .Li_loop
.Li_done:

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
.Ldot_loop:
    cmpq    %rdi, %rax
    jge     .Ldot_done
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ldot_loop
.Ldot_done:
    popq    %rbp
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
