.section .rodata
.LC6:
    .long 0x00000000
    .long 0x40180000      # 6.0 as double
.LCneg1:
    .long 0x00000000
    .long 0xBFF00000      # -1.0 as double
.LCsign:
    .long 0x00000000
    .long 0x80000000      # sign bit for double

.section .text
.global cg
.hidden cg
.type cg, @function

# Subroutine: stencil application (scalar, uses stack for temporaries)
# Arguments: rdi = u, rsi = out, rdx = nx, rcx = ny, r8 = nz, r9 = stride_i
.Lstencil:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp

    mov %rdi, -8(%rbp)    # u_base
    mov %rsi, -16(%rbp)   # out_base
    mov %rdx, -24(%rbp)   # nx
    mov %rcx, -32(%rbp)   # ny
    mov %r8,  -40(%rbp)   # nz
    mov %r9,  -48(%rbp)   # stride_i

    movsd .LC6(%rip), %xmm7   # 6.0

    movq $0, -56(%rbp)        # i = 0
.Lstencil_i_loop:
    mov -56(%rbp), %rax
    cmp -24(%rbp), %rax
    jge .Lstencil_i_end

    # u_i = u_base + i*stride_i
    mov -8(%rbp), %rax
    mov -48(%rbp), %rcx
    imul -56(%rbp), %rcx
    add %rax, %rcx
    mov %rcx, -64(%rbp)       # u_i

    # out_i
    mov -16(%rbp), %rax
    mov -48(%rbp), %rcx
    imul -56(%rbp), %rcx
    add %rax, %rcx
    mov %rcx, -72(%rbp)       # out_i

    # u_im1
    cmpq $0, -56(%rbp)
    je .Lstencil_i0
    mov -64(%rbp), %rax
    sub -48(%rbp), %rax
    mov %rax, -80(%rbp)
    jmp .Lstencil_i_not0
.Lstencil_i0:
    movq $0, -80(%rbp)
.Lstencil_i_not0:

    # u_ip1
    mov -24(%rbp), %rax
    dec %rax
    cmp -56(%rbp), %rax
    jl .Lstencil_ilast
    mov -64(%rbp), %rax
    add -48(%rbp), %rax
    mov %rax, -88(%rbp)
    jmp .Lstencil_inotlast
.Lstencil_ilast:
    movq $0, -88(%rbp)
.Lstencil_inotlast:

    movq $0, -96(%rbp)        # j = 0
.Lstencil_j_loop:
    mov -96(%rbp), %rax
    cmp -32(%rbp), %rax
    jge .Lstencil_j_end

    # u_ij = u_i + j*nz
    mov -64(%rbp), %rax
    mov -40(%rbp), %rcx
    imul -96(%rbp), %rcx
    add %rax, %rcx
    mov %rcx, -104(%rbp)      # u_ij

    # out_ij
    mov -72(%rbp), %rax
    mov -40(%rbp), %rcx
    imul -96(%rbp), %rcx
    add %rax, %rcx
    mov %rcx, -112(%rbp)      # out_ij

    # u_ij_m1
    cmpq $0, -96(%rbp)
    je .Lstencil_j0
    mov -104(%rbp), %rax
    sub -40(%rbp), %rax
    mov %rax, -120(%rbp)
    jmp .Lstencil_j_not0
.Lstencil_j0:
    movq $0, -120(%rbp)
.Lstencil_j_not0:

    # u_ij_p1
    mov -32(%rbp), %rax
    dec %rax
    cmp -96(%rbp), %rax
    jl .Lstencil_jlast
    mov -104(%rbp), %rax
    add -40(%rbp), %rax
    mov %rax, -128(%rbp)
    jmp .Lstencil_jnotlast
.Lstencil_jlast:
    movq $0, -128(%rbp)
.Lstencil_jnotlast:

    movq $0, -136(%rbp)       # k = 0
.Lstencil_k_loop:
    mov -136(%rbp), %rax
    cmp -40(%rbp), %rax
    jge .Lstencil_k_end

    mov -104(%rbp), %rcx
    movsd (%rcx,%rax,8), %xmm0
    mulsd %xmm7, %xmm0        # 6*cur

    test %rax, %rax
    jz .Lstencil_k_left0
    movsd -8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_left0:

    lea 1(%rax), %rcx
    cmp -40(%rbp), %rcx
    jge .Lstencil_k_right0
    mov -104(%rbp), %rcx
    movsd 8(%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_right0:

    mov -120(%rbp), %rcx
    test %rcx, %rcx
    jz .Lstencil_k_jm1_0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_jm1_0:

    mov -128(%rbp), %rcx
    test %rcx, %rcx
    jz .Lstencil_k_jp1_0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_jp1_0:

    mov -80(%rbp), %rcx
    test %rcx, %rcx
    jz .Lstencil_k_im1_0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_im1_0:

    mov -88(%rbp), %rcx
    test %rcx, %rcx
    jz .Lstencil_k_ip1_0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_k_ip1_0:

    mov -112(%rbp), %rcx
    movsd %xmm0, (%rcx,%rax,8)

    incq -136(%rbp)
    jmp .Lstencil_k_loop
.Lstencil_k_end:

    incq -96(%rbp)
    jmp .Lstencil_j_loop
.Lstencil_j_end:

    incq -56(%rbp)
    jmp .Lstencil_i_loop
.Lstencil_i_end:

    leave
    ret

# Subroutine: copy n doubles from src (rdi) to dest (rsi), rdx = n
.Lcopy:
    push %rbp
    mov %rsp, %rbp
    test %rdx, %rdx
    jz .Lcopy_end
    mov %rdx, %rcx
    shr $2, %rcx
    jz .Lcopy_tail
.Lcopy_vec_loop:
    vmovupd (%rdi), %ymm0
    vmovupd %ymm0, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .Lcopy_vec_loop
.Lcopy_tail:
    and $3, %rdx
    jz .Lcopy_end
    mov %rdx, %rcx
.Lcopy_scalar_loop:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Lcopy_scalar_loop
.Lcopy_end:
    pop %rbp
    ret

# Subroutine: y = alpha*x + y
# xmm0 = alpha, rdi = x, rsi = y, rdx = n
.Laxpy:
    push %rbp
    mov %rsp, %rbp
    vbroadcastsd %xmm0, %ymm0
    test %rdx, %rdx
    jz .Laxpy_end
    mov %rdx, %rcx
    shr $2, %rcx
    jz .Laxpy_tail
.Laxpy_vec_loop:
    vmovupd (%rdi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rsi), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .Laxpy_vec_loop
.Laxpy_tail:
    and $3, %rdx
    jz .Laxpy_end
    mov %rdx, %rcx
.Laxpy_scalar_loop:
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Laxpy_scalar_loop
.Laxpy_end:
    vzeroupper
    pop %rbp
    ret

# Subroutine: dot product of a (rdi) and b (rsi), length n (rdx), returns sum in xmm0
.Ldot:
    push %rbp
    mov %rsp, %rbp
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    test %rdx, %rdx
    jz .Ldot_sum
    mov %rdx, %rcx
    shr $4, %rcx
    jz .Ldot_rem
.Ldot_vec_loop:
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rdi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rdi), %ymm4
    vmovupd 64(%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rdi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    add $128, %rdi
    add $128, %rsi
    dec %rcx
    jnz .Ldot_vec_loop
.Ldot_rem:
    mov %rdx, %rcx
    and $15, %rcx
    shr $2, %rcx
    jz .Ldot_scalar
.Ldot_rem_vec:
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .Ldot_rem_vec
.Ldot_scalar:
    and $3, %rdx
    jz .Ldot_sum
    mov %rdx, %rcx
.Ldot_scalar_loop:
    movsd (%rdi), %xmm4
    movsd (%rsi), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    add $8, %rdi
    add $8, %rsi
    dec %rcx
    jnz .Ldot_scalar_loop
.Ldot_sum:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper
    pop %rbp
    ret

# Main CG function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    mov %rdi, 0(%rsp)      # nx
    mov %rsi, 8(%rsp)      # ny
    mov %rdx, 16(%rsp)     # nz
    mov %r8,  24(%rsp)     # b
    mov %r9,  32(%rsp)     # x
    mov 120(%rsp), %rax    # work (7th argument)
    mov %rax, 40(%rsp)

    # stride_i = ny * nz
    mov 8(%rsp), %rax
    imul 16(%rsp), %rax
    mov %rax, 48(%rsp)
    mov %rax, %rbp         # stride_i in rbp

    # N = nx * stride_i
    mov 0(%rsp), %rax
    imul %rbp, %rax
    mov %rax, 56(%rsp)
    mov %rax, %r15         # N in r15

    # r = work, p = r + N*8, q = p + N*8
    mov 40(%rsp), %rax
    mov %rax, %r14         # r
    lea (%r14,%r15,8), %r12 # p
    lea (%r12,%r15,8), %r13 # q

    mov %rcx, %rbx         # iters

    # Initial r = b - A(x)
    mov 32(%rsp), %rdi     # x
    mov %r14, %rsi         # r
    mov 0(%rsp), %rdx      # nx
    mov 8(%rsp), %rcx      # ny
    mov 16(%rsp), %r8      # nz
    mov %rbp, %r9          # stride_i
    call .Lstencil

    # q = A(x) (saved in r), copy to q
    mov %r14, %rdi
    mov %r13, %rsi
    mov %r15, %rdx
    call .Lcopy

    # r = b
    mov 24(%rsp), %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    call .Lcopy

    # r = r - q
    movsd .LCneg1(%rip), %xmm0
    mov %r13, %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    call .Laxpy

    # p = r
    mov %r14, %rdi
    mov %r12, %rsi
    mov %r15, %rdx
    call .Lcopy

    # rr = dot(r, r)
    mov %r14, %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    call .Ldot
    movapd %xmm0, %xmm1    # rr in xmm1

    test %rbx, %rbx
    jz .Lcg_end_loop
.Lcg_loop:
    # q = A(p)
    mov %r12, %rdi
    mov %r13, %rsi
    mov 0(%rsp), %rdx
    mov 8(%rsp), %rcx
    mov 16(%rsp), %r8
    mov %rbp, %r9
    call .Lstencil

    # p_dot_q = dot(p, q)
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r15, %rdx
    call .Ldot

    # alpha = rr / p_dot_q
    movapd %xmm0, %xmm2    # p_dot_q
    movapd %xmm1, %xmm0    # rr
    divsd %xmm2, %xmm0     # alpha

    # x = x + alpha * p
    mov 32(%rsp), %rsi     # x
    mov %r12, %rdi         # p
    mov %r15, %rdx
    call .Laxpy

    # r = r - alpha * q
    movapd %xmm0, %xmm2
    xorpd .LCsign(%rip), %xmm2  # -alpha
    movapd %xmm2, %xmm0
    mov %r13, %rdi         # q
    mov %r14, %rsi         # r
    mov %r15, %rdx
    call .Laxpy

    # rr_new = dot(r, r)
    mov %r14, %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    call .Ldot
    movapd %xmm0, %xmm2    # rr_new

    # beta = rr_new / rr
    divsd %xmm1, %xmm0     # beta

    # p = r + beta * p
    mov %r14, %rdi         # r
    mov %r12, %rsi         # p
    mov %r15, %rdx
    call .Laxpy

    # rr = rr_new
    movapd %xmm2, %xmm1

    dec %rbx
    jnz .Lcg_loop

.Lcg_end_loop:
    movapd %xmm1, %xmm0    # return rr

    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size cg, .-cg
