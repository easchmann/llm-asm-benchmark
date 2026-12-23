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
    subq    $128, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)    # nx
    movq    %rsi, -16(%rbp)   # ny
    movq    %rdx, -24(%rbp)   # nz
    movq    %rcx, -32(%rbp)   # iters
    movq    %r8, -40(%rbp)    # b
    movq    %r9, -48(%rbp)    # x
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)   # work

    # n = nx*ny*nz
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -64(%rbp)   # n

    # Compute ny*nz for stride
    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -72(%rbp)   # ny*nz

    # r = work, p = work+n, q = work+2n
    movq    -56(%rbp), %rax
    movq    %rax, -80(%rbp)   # r
    movq    -64(%rbp), %rcx
    leaq    (%rax,%rcx,8), %rdx
    movq    %rdx, -88(%rbp)   # p
    shlq    $1, %rcx
    leaq    (%rax,%rcx,8), %rdx
    movq    %rdx, -96(%rbp)   # q

    # apply(nx,ny,nz, x, q) - inline as helper
    movq    -8(%rbp), %rdi
    movq    -16(%rbp), %rsi
    movq    -24(%rbp), %rdx
    movq    -48(%rbp), %rcx
    movq    -96(%rbp), %r8
    call    apply_function

    # r[i] = b[i] - q[i]; p[i] = r[i]
    xorl    %eax, %eax
.Linit_loop:
    cmpq    -64(%rbp), %rax
    jge     .Linit_done
    movq    -40(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    movq    -96(%rbp), %rcx
    subsd   (%rcx,%rax,8), %xmm0
    movq    -80(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    movq    -88(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Linit_loop
.Linit_done:

    # rr = dot(n, r, r)
    movq    -64(%rbp), %rdi
    movq    -80(%rbp), %rsi
    movq    -80(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, -104(%rbp)  # rr

    # Main CG loop
    xorl    %ebx, %ebx        # it = 0
.Lcg_loop:
    cmpq    -32(%rbp), %rbx
    jge     .Lcg_done

    # apply(nx,ny,nz, p, q)
    movq    -8(%rbp), %rdi
    movq    -16(%rbp), %rsi
    movq    -24(%rbp), %rdx
    movq    -88(%rbp), %rcx
    movq    -96(%rbp), %r8
    call    apply_function

    # alpha = rr / dot(p, q)
    movq    -64(%rbp), %rdi
    movq    -88(%rbp), %rsi
    movq    -96(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, -112(%rbp) # dot result
    movsd   -104(%rbp), %xmm0
    divsd   -112(%rbp), %xmm0
    movsd   %xmm0, -120(%rbp) # alpha

    # x += alpha*p ; r -= alpha*q
    xorl    %eax, %eax
.Laxpy_loop:
    cmpq    -64(%rbp), %rax
    jge     .Laxpy_done
    movq    -48(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    movq    -88(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   -120(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movq    -48(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)

    movq    -80(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    movq    -96(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   -120(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movq    -80(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Laxpy_loop
.Laxpy_done:

    # rr_new = dot(r, r)
    movq    -64(%rbp), %rdi
    movq    -80(%rbp), %rsi
    movq    -80(%rbp), %rdx
    call    dot_function
    movsd   %xmm0, -128(%rbp) # rr_new

    # beta = rr_new / rr
    movsd   -128(%rbp), %xmm0
    divsd   -104(%rbp), %xmm0
    movsd   %xmm0, -136(%rbp) # beta

    movsd   -128(%rbp), %xmm0
    movsd   %xmm0, -104(%rbp)  # rr = rr_new

    # p = r + beta*p
    xorl    %eax, %eax
.Lupdate_p:
    cmpq    -64(%rbp), %rax
    jge     .Lupdate_done
    movq    -80(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm0
    movq    -88(%rbp), %rcx
    movsd   (%rcx,%rax,8), %xmm1
    mulsd   -136(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movq    -88(%rbp), %rcx
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lupdate_p
.Lupdate_done:

    incq    %rbx
    jmp     .Lcg_loop
.Lcg_done:

    movsd   -104(%rbp), %xmm0  # return rr
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Helper: apply(nx,ny,nz,u,v)
# rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
# Preserves all callee-saved registers
apply_function:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, -8(%rbp)    # nx
    movq    %rsi, -16(%rbp)   # ny
    movq    %rdx, -24(%rbp)   # nz
    movq    %rcx, -32(%rbp)   # u
    movq    %r8, -40(%rbp)    # v

    movq    -16(%rbp), %rax
    imulq   -24(%rbp), %rax
    movq    %rax, -48(%rbp)   # ny*nz stride

    xorl    %r10d, %r10d      # i
.Li_loop:
    cmpq    -8(%rbp), %r10
    jge     .Li_done
    xorl    %r11d, %r11d      # j
.Lj_loop:
    cmpq    -16(%rbp), %r11
    jge     .Lj_done
    xorl    %r8d, %r8d        # k
.Lk_loop:
    cmpq    -24(%rbp), %r8
    jge     .Lk_done

    # c = (i*ny + j)*nz + k
    movq    %r10, %rax
    imulq   -16(%rbp), %rax
    addq    %r11, %rax
    imulq   -24(%rbp), %rax
    addq    %r8, %rax
    movq    %rax, %rcx        # c

    movq    -32(%rbp), %rdx
    movsd   (%rdx,%rcx,8), %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm0      # 6*u[c]

    # i>0
    testq   %r10, %r10
    jle     .Lskip_i_prev
    movq    %rcx, %rax
    subq    -48(%rbp), %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_prev:

    # i<nx-1
    movq    -8(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r10
    jge     .Lskip_i_next
    movq    %rcx, %rax
    addq    -48(%rbp), %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_i_next:

    # j>0
    testq   %r11, %r11
    jle     .Lskip_j_prev
    movq    %rcx, %rax
    subq    -24(%rbp), %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_prev:

    # j<ny-1
    movq    -16(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r11
    jge     .Lskip_j_next
    movq    %rcx, %rax
    addq    -24(%rbp), %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_j_next:

    # k>0
    testq   %r8, %r8
    jle     .Lskip_k_prev
    movq    %rcx, %rax
    decq    %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_prev:

    # k<nz-1
    movq    -24(%rbp), %rax
    decq    %rax
    cmpq    %rax, %r8
    jge     .Lskip_k_next
    movq    %rcx, %rax
    incq    %rax
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
.Lskip_k_next:

    movq    -40(%rbp), %rdx
    movsd   %xmm0, (%rdx,%rcx,8)

    incq    %r8
    jmp     .Lk_loop
.Lk_done:
    incq    %r11
    jmp     .Lj_loop
.Lj_done:
    incq    %r10
    jmp     .Li_loop
.Li_done:

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Helper: dot(n, a, b) -> xmm0
# rdi=n, rsi=a, rdx=b
# Preserves all callee-saved registers
dot_function:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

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
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
