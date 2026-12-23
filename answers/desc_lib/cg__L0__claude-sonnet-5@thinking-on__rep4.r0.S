/* x86-64 AT&T syntax implementation of:
 *
 * double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work)
 *
 * Internal calling convention for helper routines (not part of the ABI,
 * only used within this file):
 *   apply_sub(rdi=u, rsi=v)  -- uses r12=nx, r13=ny, r14=nz, rbx=ny*nz
 *   dot_sub(rdi=a, rsi=b)    -- uses r15=n, returns sum in xmm0
 * Both preserve rbx, rbp, r12, r13, r14, r15.
 */

    .section .rodata
    .align 8
six_const:
    .double 6.0

    .section .text
    .globl cg
    .type cg, @function
cg:
    movq    %rcx, %r10          # save iters (4th arg)
    movq    8(%rsp), %r11       # save work pointer (7th arg, on stack)

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # stack layout (from %rsp):
    #  0: b_ptr   8: x_ptr  16: r_ptr  24: p_ptr
    # 32: q_ptr  40: iters 48: rr     56: alpha

    movq    %rdi, %r12           # nx
    movq    %rsi, %r13           # ny
    movq    %rdx, %r14           # nz
    movq    %r8, 0(%rsp)         # b_ptr
    movq    %r9, 8(%rsp)         # x_ptr
    movq    %r10, 40(%rsp)       # iters

    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %r15           # n = nx*ny*nz

    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, %rbx           # stride_i = ny*nz

    movq    %r15, %rax
    shlq    $3, %rax             # n*8 bytes
    movq    %r11, %rcx           # r_ptr = work
    leaq    (%r11,%rax,1), %rdx  # p_ptr = work + n
    leaq    (%r11,%rax,2), %r8   # q_ptr = work + 2n

    movq    %rcx, 16(%rsp)
    movq    %rdx, 24(%rsp)
    movq    %r8, 32(%rsp)

    # Step 1: apply(x, q)
    movq    8(%rsp), %rdi
    movq    32(%rsp), %rsi
    call    apply_sub

    # Step 2: r[i] = b[i]-q[i]; p[i] = r[i]; rr = sum r[i]*r[i]
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
    movq    0(%rsp), %rcx         # b_ptr
    movq    32(%rsp), %rdx        # q_ptr
    movq    16(%rsp), %r8         # r_ptr
    movq    24(%rsp), %r9         # p_ptr
cg_init_loop:
    cmpq    %r15, %rax
    jge     cg_init_done
    movsd   (%rcx,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8,%rax,8)
    movsd   %xmm1, (%r9,%rax,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     cg_init_loop
cg_init_done:
    movsd   %xmm0, 48(%rsp)        # rr

    movq    40(%rsp), %rbp         # iters counter
cg_main_loop:
    cmpq    $0, %rbp
    jle     cg_main_done

    movq    24(%rsp), %rdi         # p_ptr
    movq    32(%rsp), %rsi         # q_ptr
    call    apply_sub

    movq    24(%rsp), %rdi
    movq    32(%rsp), %rsi
    call    dot_sub                 # xmm0 = dot(p,q)

    movsd   48(%rsp), %xmm1         # rr
    divsd   %xmm0, %xmm1            # alpha = rr / pq
    movsd   %xmm1, 56(%rsp)

    xorpd   %xmm0, %xmm0            # rr_new accumulator
    xorq    %rax, %rax
    movq    8(%rsp), %rcx           # x_ptr
    movq    24(%rsp), %rdx          # p_ptr
    movq    16(%rsp), %r8           # r_ptr
    movq    32(%rsp), %r9           # q_ptr
    movsd   56(%rsp), %xmm3         # alpha
cg_update_loop:
    cmpq    %r15, %rax
    jge     cg_update_done
    movsd   (%rdx,%rax,8), %xmm1    # p[i]
    mulsd   %xmm3, %xmm1            # alpha*p[i]
    movsd   (%rcx,%rax,8), %xmm2    # x[i]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)    # x[i] updated

    movsd   (%r9,%rax,8), %xmm1     # q[i]
    mulsd   %xmm3, %xmm1            # alpha*q[i]
    movsd   (%r8,%rax,8), %xmm2     # r[i]
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rax,8)     # r[i] updated
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0            # rr_new += r[i]^2
    incq    %rax
    jmp     cg_update_loop
cg_update_done:

    movsd   48(%rsp), %xmm4         # rr (old)
    movsd   %xmm0, %xmm5            # rr_new
    divsd   %xmm4, %xmm5            # beta = rr_new/rr
    movsd   %xmm0, 48(%rsp)         # rr = rr_new

    xorq    %rax, %rax
    movq    24(%rsp), %rdx          # p_ptr
    movq    16(%rsp), %r8           # r_ptr
cg_p_update_loop:
    cmpq    %r15, %rax
    jge     cg_p_update_done
    movsd   (%rdx,%rax,8), %xmm1    # p[i]
    mulsd   %xmm5, %xmm1            # beta*p[i]
    movsd   (%r8,%rax,8), %xmm2     # r[i]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)    # p[i] = r[i] + beta*p[i]
    incq    %rax
    jmp     cg_p_update_loop
cg_p_update_done:

    decq    %rbp
    jmp     cg_main_loop
cg_main_done:

    movsd   48(%rsp), %xmm0         # return value = rr

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size cg, .-cg

/* apply_sub: v = A*u, where A is the 7-point stencil described in the
 * problem statement.
 * in:  rdi = u, rsi = v
 * uses: r12=nx, r13=ny, r14=nz, rbx=ny*nz (all preserved)
 * scratch: rax, rcx, rdx, r8, r9, r10, r11, xmm0, xmm1
 */
apply_sub:
    xorq    %r8, %r8                # i = 0
apply_i_loop:
    cmpq    %r12, %r8
    jge     apply_i_done
    xorq    %r9, %r9                # j = 0
apply_j_loop:
    cmpq    %r13, %r9
    jge     apply_j_done
    movq    %r8, %rax
    imulq   %rbx, %rax              # i*stride_i
    movq    %r9, %rcx
    imulq   %r14, %rcx              # j*nz
    addq    %rcx, %rax              # c_base
    xorq    %r10, %r10              # k = 0
apply_k_loop:
    cmpq    %r14, %r10
    jge     apply_k_done
    movq    %rax, %rdx
    addq    %r10, %rdx              # c = c_base + k
    leaq    (%rdi,%rdx,8), %r11
    movsd   (%r11), %xmm0
    mulsd   six_const(%rip), %xmm0  # s = 6*u[c]

    testq   %r8, %r8
    jz      apply_i_lo_skip
    movq    %rdx, %rcx
    subq    %rbx, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_i_lo_skip:

    leaq    1(%r8), %rcx
    cmpq    %r12, %rcx
    jge     apply_i_hi_skip
    movq    %rdx, %rcx
    addq    %rbx, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_i_hi_skip:

    testq   %r9, %r9
    jz      apply_j_lo_skip
    movq    %rdx, %rcx
    subq    %r14, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_j_lo_skip:

    leaq    1(%r9), %rcx
    cmpq    %r13, %rcx
    jge     apply_j_hi_skip
    movq    %rdx, %rcx
    addq    %r14, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_j_hi_skip:

    testq   %r10, %r10
    jz      apply_k_lo_skip
    movq    %rdx, %rcx
    subq    $1, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_k_lo_skip:

    leaq    1(%r10), %rcx
    cmpq    %r14, %rcx
    jge     apply_k_hi_skip
    movq    %rdx, %rcx
    addq    $1, %rcx
    movsd   (%rdi,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
apply_k_hi_skip:

    movsd   %xmm0, (%rsi,%rdx,8)

    incq    %r10
    jmp     apply_k_loop
apply_k_done:
    incq    %r9
    jmp     apply_j_loop
apply_j_done:
    incq    %r8
    jmp     apply_i_loop
apply_i_done:
    ret

/* dot_sub: returns in xmm0 the dot product of a and b over n elements.
 * in: rdi = a, rsi = b
 * uses: r15 = n (preserved)
 * scratch: rax, xmm0, xmm1
 */
dot_sub:
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
dot_loop:
    cmpq    %r15, %rax
    jge     dot_done
    movsd   (%rdi,%rax,8), %xmm1
    mulsd   (%rsi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     dot_loop
dot_done:
    ret
