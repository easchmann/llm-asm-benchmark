    .text
    .globl cg

# cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, stack+8=work
#
# A = 7-point Laplacian with zero Dirichlet boundary.
# Stores: p = work, Ap = work+N, r = work+2N
# Returns final r^T r

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12        # r12 = nx
    movq %rsi, %r13        # r13 = ny
    movq %rdx, %r14        # r14 = nz
    movq %rcx, %r15        # r15 = iters
    movq %r8, %rbx         # rbx = b
    movq %r9, %r11         # r11 = x
    movq 16(%rbp), %r10    # r10 = work

    # Compute N = nx*ny*nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, %r9         # r9 = N

    # Set up pointers
    movq %r10, %r8         # r8 = p = work
    leaq (%r10,%r9,8), %rax
    movq %rax, %rsi        # rsi = Ap = work+N
    leaq (%rsi,%r9,8), %rdi
    movq %rdi, %rdx        # rdx = r = work+2N

    # Save pointers on stack
    pushq %r8              # p
    pushq %rsi             # Ap
    pushq %rdx             # r
    pushq %r9              # N

    # =====================
    # Compute r = b - A*x0
    # =====================
    xorl %r8d, %r8d
.L_init_i:
    cmpq %r12, %r8
    jge .L_init_done
    xorl %r9d, %r9d
.L_init_j:
    cmpq %r13, %r9
    jge .L_init_j_end
    xorl %r10d, %r10d
.L_init_k:
    cmpq %r14, %r10
    jge .L_init_k_end

    # idx = ((i*ny + j)*nz + k)
    movq %r8, %rdi
    imulq %r13, %rdi
    addq %r9, %rdi
    imulq %r14, %rdi
    addq %r10, %rdi

    # Compute A*x[idx] = 6*x[idx] - neighbors
    movsd (%r11,%rdi,8), %xmm0
    mulsd .L_six(%rip), %xmm0

    # i-1
    testq %r8, %r8
    jz .L_no_minus_i
    movq %r13, %rax
    imulq %r14, %rax
    movq %rdi, %rcx
    subq %rax, %rcx
    movsd (%r11,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_minus_i:
    # i+1
    leaq 1(%r8), %rax
    cmpq %r12, %rax
    jge .L_no_plus_i
    movq %r13, %rcx
    imulq %r14, %rcx
    movq %rdi, %rax
    addq %rcx, %rax
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_plus_i:
    # j-1
    testq %r9, %r9
    jz .L_no_minus_j
    movq %rdi, %rax
    subq %r14, %rax
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_minus_j:
    # j+1
    leaq 1(%r9), %rax
    cmpq %r13, %rax
    jge .L_no_plus_j
    movq %rdi, %rax
    addq %r14, %rax
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_plus_j:
    # k-1
    testq %r10, %r10
    jz .L_no_minus_k
    movq %rdi, %rax
    decq %rax
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_minus_k:
    # k+1
    leaq 1(%r10), %rax
    cmpq %r14, %rax
    jge .L_no_plus_k
    movq %rdi, %rax
    incq %rax
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_no_plus_k:

    # r[idx] = b[idx] - (A*x)[idx]
    movsd (%rbx,%rdi,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rdi,8)

    incq %r10
    jmp .L_init_k
.L_init_k_end:
    incq %r9
    jmp .L_init_j
.L_init_j_end:
    incq %r8
    jmp .L_init_i
.L_init_done:

    # Copy r to p
    movq 0(%rsp), %r8       # p
    movq 8(%rsp), %rsi      # Ap
    movq 16(%rsp), %rdx     # r
    movq 24(%rsp), %r9      # N
    xorl %r10d, %r10d
.L_copy:
    cmpq %r9, %r10
    jge .L_copy_done
    movsd (%rdx,%r10,8), %xmm0
    movsd %xmm0, (%r8,%r10,8)
    incq %r10
    jmp .L_copy
.L_copy_done:

    # Compute initial rho = r^T r
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d
.L_rho:
    cmpq %r9, %r10
    jge .L_rho_done
    movsd (%rdx,%r10,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_rho
.L_rho_done:
    movsd %xmm0, %xmm15     # rho in xmm15

    # Check if iters == 0
    testq %r15, %r15
    je .L_end

    # Save original x, b pointers (we'll need x for updating)
    pushq %r11             # x
    pushq %rbx             # b

    # Main CG loop
    movq %r15, %rax        # loop counter
.L_cg_iter:
    # =====================
    # Compute Ap = A*p
    # =====================
    xorl %r10d, %r10d      # i
.L_ap_loop:
    cmpq %r12, %r10
    jge .L_ap_done
    xorl %r11d, %r11d      # j
.L_ap_j:
    cmpq %r13, %r11
    jge .L_ap_j_end
    xorl %r15d, %r15d      # k
.L_ap_k:
    cmpq %r14, %r15
    jge .L_ap_k_end

    # idx
    movq %r10, %rdi
    imulq %r13, %rdi
    addq %r11, %rdi
    imulq %r14, %rdi
    addq %r15, %rdi

    movsd (%r8,%rdi,8), %xmm0
    mulsd .L_six(%rip), %xmm0

    testq %r10, %r10
    jz .L_ap_no_mi
    movq %r13, %rcx
    imulq %r14, %rcx
    movq %rdi, %rax
    subq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_mi:
    leaq 1(%r10), %rax
    cmpq %r12, %rax
    jge .L_ap_no_pi
    movq %r13, %rcx
    imulq %r14, %rcx
    movq %rdi, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_pi:
    testq %r11, %r11
    jz .L_ap_no_mj
    movq %rdi, %rax
    subq %r14, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_mj:
    leaq 1(%r11), %rax
    cmpq %r13, %rax
    jge .L_ap_no_pj
    movq %rdi, %rax
    addq %r14, %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_pj:
    testq %r15, %r15
    jz .L_ap_no_mk
    movq %rdi, %rax
    decq %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_mk:
    leaq 1(%r15), %rax
    cmpq %r14, %rax
    jge .L_ap_no_pk
    movq %rdi, %rax
    incq %rax
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_no_pk:

    movsd %xmm0, (%rsi,%rdi,8)

    incq %r15
    jmp .L_ap_k
.L_ap_k_end:
    incq %r11
    jmp .L_ap_j
.L_ap_j_end:
    incq %r10
    jmp .L_ap_loop
.L_ap_done:

    # Compute pAp = p^T Ap
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d
.L_pAp_loop:
    cmpq %r9, %r10
    jge .L_pAp_done
    movsd (%r8,%r10,8), %xmm1
    movsd (%rsi,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_pAp_loop
.L_pAp_done:

    # alpha = rho / pAp
    movsd %xmm0, %xmm14
    movsd %xmm15, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm14     # alpha in xmm14

    # x += alpha * p
    xorl %r10d, %r10d
.L_x_update:
    cmpq %r9, %r10
    jge .L_x_done
    movsd (%r11,%r10,8), %xmm0
    movsd (%r8,%r10,8), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%r10,8)
    incq %r10
    jmp .L_x_update
.L_x_done:

    # r -= alpha * Ap
    xorl %r10d, %r10d
.L_r_update:
    cmpq %r9, %r10
    jge .L_r_done
    movsd (%rdx,%r10,8), %xmm0
    movsd (%rsi,%r10,8), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%r10,8)
    incq %r10
    jmp .L_r_update
.L_r_done:

    # new_rho = r^T r
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d
.L_new_rho:
    cmpq %r9, %r10
    jge .L_new_rho_done
    movsd (%rdx,%r10,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r10
    jmp .L_new_rho
.L_new_rho_done:

    # beta = new_rho / rho
    movsd %xmm0, %xmm14
    movsd %xmm15, %xmm0
    divsd %xmm14, %xmm0
    movsd %xmm0, %xmm13     # beta in xmm13

    # rho = new_rho
    movsd %xmm14, %xmm15

    # p = r + beta*p
    xorl %r10d, %r10d
.L_p_update:
    cmpq %r9, %r10
    jge .L_p_done
    movsd (%rdx,%r10,8), %xmm0
    movsd (%r8,%r10,8), %xmm1
    mulsd %xmm13, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%r10,8)
    incq %r10
    jmp .L_p_update
.L_p_done:

    decq %rax
    jnz .L_cg_iter

.L_end:
    # return rho (xmm15) in xmm0
    movsd %xmm15, %xmm0

    # Clean stack: we pushed 6 regs + 4 pointers + 2 saved = 12 quadwords
    # Actually count: pushq %rbp, %rbx, %r12, %r13, %r14, %r15 (6)
    # then pushq p, Ap, r, N (4) = 10
    # then pushq x, b (2) = 12 total (only if iters>0)
    # We handle by adding back 96 bytes if the last two were pushed.
    # We’ll check iters was >0: if so we have 96 bytes; else 80 bytes.
    # But it’s simpler to just always restore correctly by using the saved stack pointer.
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.L_six:
    .double 6.0
.size cg, .-cg
