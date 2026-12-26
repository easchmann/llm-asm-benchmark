.text
.globl cg
.type cg,@function

# double cg(long nx, long ny, long nz, long iters,
#            const double *b, double *x, double *work)
# SysV: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work (rsp+0=retaddr)
cg:
    movq 8(%rsp), %r10          # work (read before prologue touches rsp)

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $144, %rsp
    # total adjustment = 48 + 144 = 192, multiple of 16 -> alignment preserved.
    # No calls to external functions are made, so strict ABI alignment at call
    # sites is not required.

    # Stack frame (offsets from current rsp), each slot 8 bytes:
    #  0: nx         8: ny        16: nz        24: iters
    # 32: stepI      40: stepJ    48: n         56: r_ptr
    # 64: p_ptr      72: q_ptr    80: b_ptr     88: x_ptr
    # 96: rr        104: pq      112: rr_new   120: alpha
    # 128: beta     136: (spare)

    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8,  80(%rsp)
    movq %r9,  88(%rsp)

    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 32(%rsp)         # stepI = ny*nz
    movq %rdx, 40(%rsp)         # stepJ = nz
    imulq %rdi, %rax
    movq %rax, 48(%rsp)         # n = nx*ny*nz

    movq %r10, %rbx              # work
    movq %rbx, 56(%rsp)          # r = work
    leaq (%rbx,%rax,8), %rbx
    movq %rbx, 64(%rsp)          # p = work + n
    leaq (%rbx,%rax,8), %rbx
    movq %rbx, 72(%rsp)          # q = work + 2n

    jmp .Lmain_body

# ---------------------------------------------------------------
# Local stencil routine: dst[idx] = 6*src[idx] - sum(in-range neighbors)
# IN: %r13 = src ptr, %r14 = dst ptr
# Clobbers: rax,rbx,rcx,rdx,rsi,rdi,r8,r9,r10,r11,r12,rbp, xmm0,xmm1,xmm2
# Does NOT touch %r13/%r14 (inputs) or the stack frame slots.
# ---------------------------------------------------------------
.Lapply_A:
    movq 0(%rsp), %r8            # nx
    movq 8(%rsp), %r9            # ny
    movq 16(%rsp), %r10          # nz
    movq 32(%rsp), %r11          # stepI
    movq 40(%rsp), %rbp          # stepJ

    xorq %rax, %rax              # i = 0
.LA_i:
    cmpq %r8, %rax
    jge .LA_i_end
    xorq %rcx, %rcx              # j = 0
.LA_j:
    cmpq %r9, %rcx
    jge .LA_j_end
    xorq %rdx, %rdx              # k = 0
.LA_k:
    cmpq %r10, %rdx
    jge .LA_k_end

    movq %rax, %rsi
    imulq %r11, %rsi
    movq %rcx, %rdi
    imulq %rbp, %rdi
    addq %rdi, %rsi
    addq %rdx, %rsi               # rsi = idx

    movsd (%r13,%rsi,8), %xmm0
    movapd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1            # xmm1 = 6*center

    testq %rax, %rax
    jz .LA_skip_im1
    movq %rsi, %r12
    subq %r11, %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_im1:

    movq %rax, %r12
    incq %r12
    cmpq %r8, %r12
    jge .LA_skip_ip1
    movq %rsi, %r12
    addq %r11, %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_ip1:

    testq %rcx, %rcx
    jz .LA_skip_jm1
    movq %rsi, %r12
    subq %rbp, %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_jm1:

    movq %rcx, %r12
    incq %r12
    cmpq %r9, %r12
    jge .LA_skip_jp1
    movq %rsi, %r12
    addq %rbp, %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_jp1:

    testq %rdx, %rdx
    jz .LA_skip_km1
    movq %rsi, %r12
    decq %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_km1:

    movq %rdx, %r12
    incq %r12
    cmpq %r10, %r12
    jge .LA_skip_kp1
    movq %rsi, %r12
    incq %r12
    movsd (%r13,%r12,8), %xmm2
    subsd %xmm2, %xmm1
.LA_skip_kp1:

    movsd %xmm1, (%r14,%rsi,8)

    incq %rdx
    jmp .LA_k
.LA_k_end:
    incq %rcx
    jmp .LA_j
.LA_j_end:
    incq %rax
    jmp .LA_i
.LA_i_end:
    ret

.Lmain_body:
    # ---- r = b - A(x) ----
    movq 88(%rsp), %r13           # src = x
    movq 56(%rsp), %r14           # dst = r
    call .Lapply_A

    movq 48(%rsp), %r15           # n (reload each time; never kept live across calls)
    movq 80(%rsp), %rax           # b
    movq 56(%rsp), %rbx           # r
    xorq %rcx, %rcx
.Linit_r_loop:
    cmpq %r15, %rcx
    jge .Linit_r_done
    movsd (%rax,%rcx,8), %xmm0
    movsd (%rbx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp .Linit_r_loop
.Linit_r_done:

    # p = r
    movq 48(%rsp), %r15
    movq 64(%rsp), %rbx           # p
    movq 56(%rsp), %rax           # r
    xorq %rcx, %rcx
.Lcopy_p_loop:
    cmpq %r15, %rcx
    jge .Lcopy_p_done
    movsd (%rax,%rcx,8), %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp .Lcopy_p_loop
.Lcopy_p_done:

    # rr = r.r
    movq 48(%rsp), %r15
    movq 56(%rsp), %rax
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
.Lrr0_loop:
    cmpq %r15, %rcx
    jge .Lrr0_done
    movsd (%rax,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lrr0_loop
.Lrr0_done:
    movsd %xmm0, 96(%rsp)          # rr

    xorq %r9, %r9                    # iteration index i = 0
.Literloop:
    movq 24(%rsp), %r15              # iters (reload; r15 not preserved across call)
    cmpq %r15, %r9
    jge .Literdone

    # q = A(p)
    movq 64(%rsp), %r13
    movq 72(%rsp), %r14
    call .Lapply_A

    # pq = p . q
    movq 48(%rsp), %r12              # n (reload after call; r12 is clobbered by Lapply_A)
    movq 64(%rsp), %rax
    movq 72(%rsp), %rbx
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
.Lpq_loop:
    cmpq %r12, %rcx
    jge .Lpq_done
    movsd (%rax,%rcx,8), %xmm1
    movsd (%rbx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lpq_loop
.Lpq_done:
    movsd %xmm0, 104(%rsp)          # pq

    # alpha = rr / pq
    movsd 96(%rsp), %xmm0            # rr
    movsd 104(%rsp), %xmm1           # pq
    divsd %xmm1, %xmm0
    movsd %xmm0, 120(%rsp)           # alpha

    # x = x + alpha*p ; r = r - alpha*q   (fused loop)
    movq 48(%rsp), %r12               # n
    movq 88(%rsp), %rax              # x
    movq 64(%rsp), %rbx              # p
    movq 56(%rsp), %rdx              # r
    movq 72(%rsp), %rsi              # q
    movsd 120(%rsp), %xmm3            # alpha (kept across loop)
    xorq %rcx, %rcx
.Lupdate_xr_loop:
    cmpq %r12, %rcx
    jge .Lupdate_xr_done
    movsd (%rbx,%rcx,8), %xmm1        # p[i]
    movsd %xmm1, %xmm2
    mulsd %xmm3, %xmm2                # alpha*p[i]
    movsd (%rax,%rcx,8), %xmm0        # x[i]
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%rcx,8)        # x[i] updated

    movsd (%rsi,%rcx,8), %xmm1        # q[i]
    mulsd %xmm3, %xmm1                # alpha*q[i]
    movsd (%rdx,%rcx,8), %xmm0        # r[i]
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)        # r[i] updated

    incq %rcx
    jmp .Lupdate_xr_loop
.Lupdate_xr_done:

    # rr_new = r.r
    movq 48(%rsp), %r12
    movq 56(%rsp), %rax
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx
.Lrrnew_loop:
    cmpq %r12, %rcx
    jge .Lrrnew_done
    movsd (%rax,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lrrnew_loop
.Lrrnew_done:
    movsd %xmm0, 112(%rsp)           # rr_new

    # beta = rr_new / rr
    movsd 112(%rsp), %xmm0
    movsd 96(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)           # beta

    # p = r + beta*p
    movq 48(%rsp), %r12
    movq 56(%rsp), %rax               # r
    movq 64(%rsp), %rbx               # p
    movsd 128(%rsp), %xmm3             # beta
    xorq %rcx, %rcx
.Lupdate_p_loop:
    cmpq %r12, %rcx
    jge .Lupdate_p_done
    movsd (%rbx,%rcx,8), %xmm1         # p[i]
    mulsd %xmm3, %xmm1                 # beta*p[i]
    movsd (%rax,%rcx,8), %xmm0         # r[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%rcx,8)
    incq %rcx
    jmp .Lupdate_p_loop
.Lupdate_p_done:

    # rr = rr_new
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 96(%rsp)

    incq %r9
    jmp .Literloop

.Literdone:
    movsd 96(%rsp), %xmm0             # return rr

    add  $144, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size cg, .-cg
