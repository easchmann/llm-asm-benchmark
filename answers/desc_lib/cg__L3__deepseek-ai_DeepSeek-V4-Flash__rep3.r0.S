    .text
    .globl cg
    .type cg, @function

# Function: cg
# Input:
#   rdi = nx
#   rsi = ny
#   rdx = nz
#   rcx = iters
#   r8  = b (pointer)
#   r9  = x (pointer)
#   stack arg: work (pointer)
# Output:
#   xmm0 = final r.r

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $56, %rsp

    # Save registers
    movq %rdi, -8(%rbp)     # nx
    movq %rsi, -16(%rbp)    # ny
    movq %rdx, -24(%rbp)    # nz
    movq %rcx, -32(%rbp)    # iters
    movq %r8, -40(%rbp)     # b
    movq %r9, -48(%rbp)     # x
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)    # work

    # Compute total number of points = nx*ny*nz
    movq -8(%rbp), %rax
    imulq -16(%rbp), %rax
    imulq -24(%rbp), %rax
    movq %rax, -64(%rbp)    # total points

    # If iters == 0, just compute r.r and return
    movq -32(%rbp), %rax
    testq %rax, %rax
    jnz .Liters_positive
    # Compute r = b - A*x and then r.r
    jmp .Lcompute_initial_residual

.Liters_positive:
    # Setup: r = work (first part), p = work+total, Ap = work+2*total
    movq -56(%rbp), %rax
    movq %rax, %r13          # r
    leaq (%r13,%rax,0), %r14 # placeholder, will fix below
    # Actually: work points are r, p, Ap
    movq %r13, %r14
    addq -64(%rbp), %r14     # p = work + total
    movq %r14, %r15
    addq -64(%rbp), %r15     # Ap = work + 2*total

    # r = b - A*x
    call compute_Ax           # we'll use inline loops instead
    # We'll write the computation directly to avoid calls.

#############################
# Inline: compute r = b - A*x
#############################
.compute_r_from_b_minus_Ax:
    movq -64(%rbp), %rcx     # npoints
    xorl %eax, %eax
.Lloop_r_init:
    cmpq %rcx, %rax
    jge .Lend_r_init
    # idx = rax
    movq %rax, %rdx
    # x val = x[rdx]
    movq -48(%rbp), %rbx
    movsd (%rbx,%rdx,8), %xmm0
    # Compute A*x at this point
    # Neighbor indices
    # i = idx / (ny*nz)
    movq -16(%rbp), %rsi
    imulq -24(%rbp), %rsi
    movq %rax, %rdi
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r8           # i
    movq %rdx, %r9           # remainder
    # j = remainder / nz
    movq -24(%rbp), %rsi
    movq %r9, %rax
    xorl %edx, %edx
    divq %rsi
    movq %rax, %r10          # j
    movq %rdx, %r11          # k
    # Now compute sum = 6*x[idx] - x[i-1,j,k] - x[i+1,j,k] - x[i,j-1,k] - x[i,j+1,k] - x[i,j,k-1] - x[i,j,k+1]
    movsd (%rbx,%rdx,8), %xmm1   # x[idx]
    movapd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    # 6* currently in xmm2
    # subtract neighbors if exist
    # neighbor i-1
    cmpq $0, %r8
    je .Lskip_i_m1
    movq %r8, %r12
    decq %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_i_m1:
    # i+1
    movq %r8, %r12
    incq %r12
    cmpq -8(%rbp), %r12
    jge .Lskip_i_p1
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_i_p1:
    # j-1
    cmpq $0, %r10
    je .Lskip_j_m1
    # base = i*ny*nz + (j-1)*nz + k
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    decq %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    addq %r11, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_j_m1:
    # j+1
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
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_j_p1:
    # k-1
    cmpq $0, %r11
    je .Lskip_k_m1
    # base = i*ny*nz + j*nz + (k-1)
    movq %r8, %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    movq %r10, %rcx
    imulq -24(%rbp), %rcx
    addq %rcx, %r12
    movq %r11, %rcx
    decq %rcx
    addq %rcx, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_k_m1:
    # k+1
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
    movsd (%rbx,%rdi,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_k_p1:
    # Now r[idx] = b[idx] - A*x[idx]
    movq -40(%rbp), %rdi
    movsd (%rdi,%rdx,8), %xmm0
    subsd %xmm2, %xmm0
    movq %r13, %rsi
    movsd %xmm0, (%rsi,%rdx,8)
    # idx++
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

    # initial r.r
    call dot_product_rr
    movsd %xmm0, -72(%rbp)   # rnorm2_prev

    movq -32(%rbp), %rax     # iter count
    movq %rax, -80(%rbp)     # iteration counter

.Lcg_loop:
    movq -80(%rbp), %rax
    testq %rax, %rax
    jle .Lcg_done

    # Compute Ap = A * p
    call compute_Ap
    # compute p·Ap
    call dot_product_pAp
    movsd %xmm0, -88(%rbp)   # pAp

    # alpha = r.r / p·Ap
    movsd -72(%rbp), %xmm0
    divsd -88(%rbp), %xmm0
    movsd %xmm0, -96(%rbp)   # alpha

    # x += alpha * p
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_x_update:
    cmpq %rcx, %rax
    jge .Lend_x_update
    movsd -96(%rbp), %xmm0
    movq %r14, %rsi
    mulsd (%rsi,%rax,8), %xmm0
    movq -48(%rbp), %rdi
    addsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_x_update
.Lend_x_update:

    # r -= alpha * Ap
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_r_update:
    cmpq %rcx, %rax
    jge .Lend_r_update
    movsd -96(%rbp), %xmm0
    movq %r15, %rsi
    mulsd (%rsi,%rax,8), %xmm0
    movq %r13, %rdi
    movsd (%rdi,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_r_update
.Lend_r_update:

    # new r.r
    call dot_product_rr
    movsd %xmm0, -104(%rbp)  # rnorm2_new

    # beta = new_rr / old_rr
    movsd -104(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)  # beta

    # p = r + beta * p
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_p_update:
    cmpq %rcx, %rax
    jge .Lend_p_update
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm0
    movsd -112(%rbp), %xmm1
    movq %r14, %rdi
    mulsd (%rdi,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_p_update
.Lend_p_update:

    # update rnorm2_prev
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)

    # decrement iteration counter
    movq -80(%rbp), %rax
    decq %rax
    movq %rax, -80(%rbp)
    jmp .Lcg_loop

.Lcg_done:
    # final r.r
    call dot_product_rr
    jmp .Lend

.Lcompute_initial_residual:
    # same as compute_r_from_b_minus_Ax but simplified: just r = b - A*x, then r.r
    call compute_r_from_b_minus_Ax
    call dot_product_rr

.Lend:
    # return value already in xmm0
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Helper: compute Ap into work+2*total
compute_Ap:
    pushq %rbp
    movq %rsp, %rbp
    # use r13 = r, r14 = p, r15 = Ap
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_Ap:
    cmpq %rcx, %rax
    jge .Lend_Ap
    # same as A*x but using p
    movq %rax, %rdx
    movq %r14, %rbx
    movsd (%rbx,%rdx,8), %xmm1
    movapd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    addsd %xmm1, %xmm2
    # neighbors same as before but using p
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
    # i-1
    cmpq $0, %r8
    je .Lskip_i_m1_ap
    movq %r8, %r12
    decq %r12
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_i_m1_ap:
    # i+1
    movq %r8, %r12
    incq %r12
    cmpq -8(%rbp), %r12
    jge .Lskip_i_p1_ap
    imulq -16(%rbp), %r12
    imulq -24(%rbp), %r12
    addq %r9, %r12
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_i_p1_ap:
    # j-1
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
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_j_m1_ap:
    # j+1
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
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_j_p1_ap:
    # k-1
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
    movsd (%rbx,%r12,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_k_m1_ap:
    # k+1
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
    movsd (%rbx,%rdi,8), %xmm3
    subsd %xmm3, %xmm2
.Lskip_k_p1_ap:
    movq %r15, %rdi
    movsd %xmm2, (%rdi,%rax,8)
    incq %rax
    jmp .Lloop_Ap
.Lend_Ap:
    popq %rbp
    ret

# dot_product_rr: sum_{i} r[i]*r[i] -> xmm0
dot_product_rr:
    pushq %rbp
    movq %rsp, %rbp
    xorpd %xmm0, %xmm0
    movq -64(%rbp), %rcx
    xorl %eax, %eax
.Lloop_dot_r:
    cmpq %rcx, %rax
    jge .Lend_dot_r
    movq %r13, %rsi
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Lloop_dot_r
.Lend_dot_r:
    popq %rbp
    ret

# dot_product_pAp: sum p[i]*Ap[i] -> xmm0
dot_product_pAp:
    pushq %rbp
    movq %rsp, %rbp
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
    popq %rbp
    ret

    .size cg, .-cg
