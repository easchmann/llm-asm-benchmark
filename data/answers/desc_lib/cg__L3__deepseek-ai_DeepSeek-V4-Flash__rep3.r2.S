    .text
    .globl cg
    .type cg, @function

# cg(nx, ny, nz, iters, b, x, work)
# rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, work at 16(%rsp)
cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $200, %rsp

    # save args
    movq %rdi, -8(%rbp)     # nx
    movq %rsi, -16(%rbp)    # ny
    movq %rdx, -24(%rbp)    # nz
    movq %rcx, -32(%rbp)    # iters
    movq %r8, -40(%rbp)     # b
    movq %r9, -48(%rbp)     # x
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)    # work

    # total = nx*ny*nz
    movq -8(%rbp), %rax
    imulq -16(%rbp), %rax
    imulq -24(%rbp), %rax
    movq %rax, -64(%rbp)

    # r = work, p = work+total, Ap = work+2*total
    movq -56(%rbp), %r13    # r
    movq %r13, %r14
    addq -64(%rbp), %r14    # p
    movq %r14, %r15
    addq -64(%rbp), %r15    # Ap

    # ---------- r = b - A*x ----------
    # For each point index idx, compute A*x using direct indexing.
    # We treat it as flat loop; we compute i,j,k via division.
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_r_init:
    cmpq %rcx, %rax
    jge .Lend_r_init
    movq %rax, %rdx
    movq -48(%rbp), %rbx   # x
    movsd (%rbx,%rdx,8), %xmm1
    movapd %xmm1, %xmm2
    addsd %xmm2, %xmm2      # 2x
    movapd %xmm2, %xmm3
    addsd %xmm3, %xmm3      # 4x
    addsd %xmm2, %xmm3      # 6x

    # i = idx / (ny*nz), rem = idx % (ny*nz)
    movq -16(%rbp), %rsi
    imulq -24(%rbp), %rsi   # ny*nz
    movq %rax, %rdi
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r8          # i
    movq %rdx, %r9          # rem = j*nz + k
    # j = rem / nz, k = rem % nz
    movq -24(%rbp), %rsi
    movq %r9, %rax
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r10         # j
    movq %rdx, %r11         # k

    # neighbours
    cmpq $0, %r8
    je .Lskip_i_m1
    movq %r8, %r12
    decq %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_i_m1:
    movq %r8, %r12
    incq %r12
    cmpq -8(%rbp), %r12
    jge .Lskip_i_p1
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_i_p1:
    cmpq $0, %r10
    je .Lskip_j_m1
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    decq %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    addq %r11, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_j_m1:
    movq %r10, %r12
    incq %r12
    cmpq -16(%rbp), %r12
    jge .Lskip_j_p1
    movq %r8, %rcx
    imulq -16(%rbp), %rcx
    imulq -24(%rbp), %rcx
    imulq -24(%rbp), %r12
    addq %rcx, %r12
    addq %r11, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_j_p1:
    cmpq $0, %r11
    je .Lskip_k_m1
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    movq %r11, %rcx
    decq %rcx
    addq %rcx, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_k_m1:
    movq %r11, %r12
    incq %r12
    cmpq -24(%rbp), %r12
    jge .Lskip_k_p1
    movq %r8, %rcx
    imulq -16(%rbp), %rcx
    imulq -24(%rbp), %rcx
    movq %r10, %rdi
    imulq -24(%rbp), %rdi
    addq %rcx, %rdi
    addq %r12, %rdi
    movsd (%rbx,%rdi,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_k_p1:

    # r[idx] = b[idx] - Ax
    movq -40(%rbp), %rdi
    movsd (%rdi,%rdx,8), %xmm0
    subsd %xmm3, %xmm0
    movq %r13, %rsi
    movsd %xmm0, (%rsi,%rdx,8)
    incq %rax
    jmp .Lloop_r_init
.Lend_r_init:

    # p = r
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_p_init:
    cmpq %rcx, %rax
    jge .Lend_p_init
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm0
    movq %r14, %rdi
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_p_init
.Lend_p_init:

    # rr = r·r
    xorpd %xmm0, %xmm0
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_dot_r0:
    cmpq %rcx, %rax
    jge .Lend_dot_r0
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Lloop_dot_r0
.Lend_dot_r0:
    movsd %xmm0, -72(%rbp)   # rr_prev

    # main loop
.Lcg_loop:
    cmpq $0, -32(%rbp)
    jle .Lcg_done

    # ---------- Ap = A*p ----------
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_Ap:
    cmpq %rcx, %rax
    jge .Lend_Ap
    movq %rax, %rdx
    movq %r14, %rbx
    movsd (%rbx,%rdx,8), %xmm1
    movapd %xmm1, %xmm2
    addsd %xmm2, %xmm2
    movapd %xmm2, %xmm3
    addsd %xmm3, %xmm3
    addsd %xmm2, %xmm3    # 6*p

    # i,j,k
    movq -16(%rbp), %rsi
    imulq -24(%rbp), %rsi
    movq %rax, %rdi
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r8
    movq %rdx, %r9
    movq -24(%rbp), %rsi
    movq %r9, %rax
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r10
    movq %rdx, %r11

    cmpq $0, %r8
    je .Lskip_i_m1_ap
    movq %r8, %r12
    decq %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_i_m1_ap:
    movq %r8, %r12
    incq %r12
    cmpq -8(%rbp), %r12
    jge .Lskip_i_p1_ap
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_i_p1_ap:
    cmpq $0, %r10
    je .Lskip_j_m1_ap
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    decq %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    addq %r11, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_j_m1_ap:
    movq %r10, %r12
    incq %r12
    cmpq -16(%rbp), %r12
    jge .Lskip_j_p1_ap
    movq %r8, %rcx
    imulq -16(%rbp), %rcx
    imulq -24(%rbp), %rcx
    imulq -24(%rbp), %r12
    addq %rcx, %r12
    addq %r11, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_j_p1_ap:
    cmpq $0, %r11
    je .Lskip_k_m1_ap
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    movq %r11, %rcx
    decq %rcx
    addq %rcx, %r12
    movsd (%rbx,%r12,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_k_m1_ap:
    movq %r11, %r12
    incq %r12
    cmpq -24(%rbp), %r12
    jge .Lskip_k_p1_ap
    movq %r8, %rcx
    imulq -16(%rbp), %rcx
    imulq -24(%rbp), %rcx
    movq %r10, %rdi
    imulq -24(%rbp), %rdi
    addq %rcx, %rdi
    addq %r12, %rdi
    movsd (%rbx,%rdi,8), %xmm0
    subsd %xmm0, %xmm3
.Lskip_k_p1_ap:

    movq %r15, %rdi
    movsd %xmm3, (%rdi,%rdx,8)
    incq %rax
    jmp .Lloop_Ap
.Lend_Ap:

    # pAp = p·Ap
    xorpd %xmm0, %xmm0
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_dot_pAp:
    cmpq %rcx, %rax
    jge .Lend_dot_pAp
    movq %r14, %rsi
    movsd (%rsi,%rax,8), %xmm1
    movq %r15, %rdi
    mulsd (%rdi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Lloop_dot_pAp
.Lend_dot_pAp:
    movsd %xmm0, -88(%rbp)

    # alpha = rr_prev / pAp
    movsd -72(%rbp), %xmm0
    divsd -88(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)

    # x += alpha*p
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_x_upd:
    cmpq %rcx, %rax
    jge .Lend_x_upd
    movsd -96(%rbp), %xmm0
    movq %r14, %rsi
    mulsd (%rsi,%rax,8), %xmm0
    movq -48(%rbp), %rdi
    addsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_x_upd
.Lend_x_upd:

    # r -= alpha*Ap
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_r_upd:
    cmpq %rcx, %rax
    jge .Lend_r_upd
    movsd -96(%rbp), %xmm0
    movq %r15, %rsi
    mulsd (%rsi,%rax,8), %xmm0
    movq %r13, %rdi
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_r_upd
.Lend_r_upd:

    # rr_new = r·r
    xorpd %xmm0, %xmm0
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_dot_rnew:
    cmpq %rcx, %rax
    jge .Lend_dot_rnew
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Lloop_dot_rnew
.Lend_dot_rnew:
    movsd %xmm0, -104(%rbp)

    # beta = rr_new / rr_prev
    movsd -104(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)

    # p = r + beta*p
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_p_upd:
    cmpq %rcx, %rax
    jge .Lend_p_upd
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm0
    movsd -112(%rbp), %xmm1
    movq %r14, %rdi
    mulsd (%rdi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_p_upd
.Lend_p_upd:

    # rr_prev = rr_new
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)

    decq -32(%rbp)
    jmp .Lcg_loop

.Lcg_done:
    # return final rr
    movsd -72(%rbp), %xmm0

    addq $200, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size cg, .-cg
