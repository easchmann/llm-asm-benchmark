.section .rodata
.align 8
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

# ------------------------------------------------------------
# Subroutine: stencil application (scalar, leaf, uses only caller-saved regs)
# Arguments: rdi = u, rsi = out, rdx = nx, rcx = ny, r8 = nz, r9 = stride_i
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1, xmm7
# ------------------------------------------------------------
.type .Lstencil, @function
.Lstencil:
    # Stack frame for saved args and locals: 6 args * 8 = 48 bytes
    sub $48, %rsp
    mov %rdi, 0(%rsp)     # u_base
    mov %rsi, 8(%rsp)     # out_base
    mov %rdx, 16(%rsp)    # nx
    mov %rcx, 24(%rsp)    # ny
    mov %r8,  32(%rsp)    # nz
    mov %r9,  40(%rsp)    # stride_i

    movsd .LC6(%rip), %xmm7   # 6.0

    xor %r10, %r10            # i = 0
.Lstencil_i_loop:
    cmp 16(%rsp), %r10
    jge .Lstencil_i_end

    xor %r11, %r11            # j = 0
.Lstencil_j_loop:
    cmp 24(%rsp), %r11
    jge .Lstencil_j_end

    xor %rax, %rax            # k = 0
.Lstencil_k_loop:
    cmp 32(%rsp), %rax
    jge .Lstencil_k_end

    # Compute linear index: idx = i*stride_i + j*stride_j + k
    # stride_j = nz = 32(%rsp)
    mov %r10, %rdx
    imul 40(%rsp), %rdx       # i*stride_i
    mov %r11, %rcx
    imul 32(%rsp), %rcx       # j*stride_j
    add %rdx, %rcx
    add %rax, %rcx            # idx
    mov 0(%rsp), %rdx         # u_base
    mov 8(%rsp), %rsi         # out_base
    lea (%rdx,%rcx,8), %rdx   # u_ptr
    lea (%rsi,%rcx,8), %rsi   # out_ptr

    # center = u_ptr[0]
    movsd (%rdx), %xmm0
    mulsd %xmm7, %xmm0        # 6*center

    # left neighbor (k-1)
    test %rax, %rax
    jz .Lstencil_no_left
    movsd -8(%rdx), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_left:

    # right neighbor (k+1)
    mov 32(%rsp), %rcx
    dec %rcx
    cmp %rax, %rcx
    jl .Lstencil_no_right
    movsd 8(%rdx), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_right:

    # up neighbor (j-1) -> stride_j
    test %r11, %r11
    jz .Lstencil_no_up
    mov 32(%rsp), %rcx        # stride_j = nz
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_up:

    # down neighbor (j+1)
    mov 24(%rsp), %rcx
    dec %rcx
    cmp %r11, %rcx
    jl .Lstencil_no_down
    mov 32(%rsp), %rcx        # stride_j = nz
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_down:

    # front neighbor (i-1) -> stride_i
    test %r10, %r10
    jz .Lstencil_no_front
    mov 40(%rsp), %rcx        # stride_i
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_front:

    # back neighbor (i+1)
    mov 16(%rsp), %rcx
    dec %rcx
    cmp %r10, %rcx
    jl .Lstencil_no_back
    mov 40(%rsp), %rcx        # stride_i
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_back:

    movsd %xmm0, (%rsi)

    inc %rax
    jmp .Lstencil_k_loop
.Lstencil_k_end:

    inc %r11
    jmp .Lstencil_j_loop
.Lstencil_j_end:

    inc %r10
    jmp .Lstencil_i_loop
.Lstencil_i_end:

    add $48, %rsp
    ret
.size .Lstencil, .-.Lstencil

# ------------------------------------------------------------
# Subroutine: copy n doubles from src (rdi) to dest (rsi), rdx = n
# Leaf, uses only caller-saved regs.
# Clobbers: rax, rcx, rdi, rsi, rdx, ymm0
# ------------------------------------------------------------
.type .Lcopy, @function
.Lcopy:
    test %rdx, %rdx
    jz .Lcopy_done

    cmp $4, %rdx
    jl .Lcopy_scalar

    mov %rdx, %rcx
    shr $2, %rcx
.Lcopy_vec_loop:
    vmovupd (%rdi), %ymm0
    vmovupd %ymm0, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .Lcopy_vec_loop

    and $3, %rdx
.Lcopy_scalar:
    test %rdx, %rdx
    jz .Lcopy_done
.Lcopy_scalar_loop:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .Lcopy_scalar_loop

.Lcopy_done:
    vzeroupper
    ret
.size .Lcopy, .-.Lcopy

# ------------------------------------------------------------
# Subroutine: y = alpha*x + y
# xmm0 = alpha, rdi = x, rsi = y, rdx = n
# Leaf, uses only caller-saved regs.
# Clobbers: rax, rcx, rdi, rsi, rdx, ymm0, ymm1, ymm2
# ------------------------------------------------------------
.type .Laxpy, @function
.Laxpy:
    vbroadcastsd %xmm0, %ymm0   # alpha in ymm0

    test %rdx, %rdx
    jz .Laxpy_done

    cmp $4, %rdx
    jl .Laxpy_scalar

    mov %rdx, %rcx
    shr $2, %rcx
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

    and $3, %rdx
.Laxpy_scalar:
    test %rdx, %rdx
    jz .Laxpy_done
.Laxpy_scalar_loop:
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .Laxpy_scalar_loop

.Laxpy_done:
    vzeroupper
    ret
.size .Laxpy, .-.Laxpy

# ------------------------------------------------------------
# Subroutine: dot product of a (rdi) and b (rsi), length n (rdx), returns sum in xmm0
# Leaf, uses only caller-saved regs.
# Clobbers: rax, rcx, rdi, rsi, rdx, r8, r9, r10, r11, ymm0-ymm5, xmm0, xmm1
# ------------------------------------------------------------
.type .Ldot, @function
.Ldot:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    test %rdx, %rdx
    jz .Ldot_scalar_only

    cmp $16, %rdx
    jl .Ldot_scalar_only

    mov %rdx, %rax
    shr $4, %rax
    jz .Ldot_rem_vec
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
    dec %rax
    jnz .Ldot_vec_loop

.Ldot_rem_vec:
    # Remainder: process in chunks of 4
    mov %rdx, %rax
    and $15, %rax
    shr $2, %rax
    jz .Ldot_scalar_rem
.Ldot_rem_vec_loop:
    vmovupd (%rdi), %ymm4
    vmovupd (%rsi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rdi
    add $32, %rsi
    dec %rax
    jnz .Ldot_rem_vec_loop

.Ldot_scalar_rem:
    # Scalar remainder (0-3 elements)
    mov %rdx, %rax
    and $3, %rax
    jz .Ldot_sum
.Ldot_scalar_loop:
    movsd (%rdi), %xmm4
    movsd (%rsi), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .Ldot_scalar_loop
    jmp .Ldot_sum

.Ldot_scalar_only:
    vxorpd %xmm0, %xmm0, %xmm0
    test %rdx, %rdx
    jz .Ldot_sum
.Ldot_scalar_only_loop:
    movsd (%rdi), %xmm4
    movsd (%rsi), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    add $8, %rdi
    add $8, %rsi
    dec %rdx
    jnz .Ldot_scalar_only_loop

.Ldot_sum:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
.size .Ldot, .-.Ldot

# ------------------------------------------------------------
# Main CG function
# ------------------------------------------------------------
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp          # Local variables (12 slots * 8)

    # Save arguments to stack slots
    mov %rdi, -8(%rbp)     # nx
    mov %rsi, -16(%rbp)    # ny
    mov %rdx, -24(%rbp)    # nz
    mov %rcx, -32(%rbp)    # iters
    mov %r8,  -40(%rbp)    # b
    mov %r9,  -48(%rbp)    # x
    mov 16(%rbp), %rax     # work (7th argument at entry+16)
    mov %rax, -56(%rbp)    # work

    # Compute stride_i = ny * nz
    mov -16(%rbp), %rax
    imul -24(%rbp), %rax
    mov %rax, -64(%rbp)    # stride_i

    # Compute N = nx * stride_i
    mov -8(%rbp), %rax
    imul -64(%rbp), %rax
    mov %rax, -72(%rbp)    # N

    # Set up work pointers: r = work, p = r + N*8, q = p + N*8
    mov -56(%rbp), %rax    # work base
    mov %rax, -80(%rbp)    # r
    mov -72(%rbp), %rcx    # N
    lea (%rax,%rcx,8), %rdx
    mov %rdx, -88(%rbp)    # p
    lea (%rdx,%rcx,8), %rdx
    mov %rdx, -96(%rbp)    # q

    mov -32(%rbp), %rbx    # iters loop counter (callee-saved)

    # ---- Initial r = b - A(x) ----
    # Compute A(x) into r
    mov -48(%rbp), %rdi    # x
    mov -80(%rbp), %rsi    # r
    mov -8(%rbp), %rdx     # nx
    mov -16(%rbp), %rcx    # ny
    mov -24(%rbp), %r8     # nz
    mov -64(%rbp), %r9     # stride_i
    call .Lstencil

    # r = b - r  (axpy with alpha=-1, x=b, y=r)
    movsd .LCneg1(%rip), %xmm0
    mov -40(%rbp), %rdi    # b
    mov -80(%rbp), %rsi    # r
    mov -72(%rbp), %rdx    # N
    call .Laxpy

    # p = r
    mov -80(%rbp), %rdi    # r
    mov -88(%rbp), %rsi    # p
    mov -72(%rbp), %rdx    # N
    call .Lcopy

    # rr = dot(r, r)
    mov -80(%rbp), %rdi
    mov -80(%rbp), %rsi
    mov -72(%rbp), %rdx
    call .Ldot
    movapd %xmm0, %xmm1    # rr in xmm1 (callee-saved xmm reg not needed, but xmm1 is caller-saved; we keep in xmm1 across loop)

    test %rbx, %rbx
    jz .Lcg_end_loop

.Lcg_loop:
    # q = A(p)
    mov -88(%rbp), %rdi    # p
    mov -96(%rbp), %rsi    # q
    mov -8(%rbp), %rdx
    mov -16(%rbp), %rcx
    mov -24(%rbp), %r8
    mov -64(%rbp), %r9
    call .Lstencil

    # p_dot_q = dot(p, q)
    mov -88(%rbp), %rdi
    mov -96(%rbp), %rsi
    mov -72(%rbp), %rdx
    call .Ldot

    # alpha = rr / p_dot_q
    movapd %xmm0, %xmm2    # p_dot_q
    movapd %xmm1, %xmm0    # rr
    divsd %xmm2, %xmm0     # alpha in xmm0

    # x = x + alpha * p
    mov -48(%rbp), %rsi    # x
    mov -88(%rbp), %rdi    # p
    mov -72(%rbp), %rdx
    call .Laxpy

    # r = r - alpha * q
    movapd %xmm0, %xmm2
    xorpd .LCsign(%rip), %xmm2  # -alpha
    movapd %xmm2, %xmm0
    mov -96(%rbp), %rdi    # q
    mov -80(%rbp), %rsi    # r
    mov -72(%rbp), %rdx
    call .Laxpy

    # rr_new = dot(r, r)
    mov -80(%rbp), %rdi
    mov -80(%rbp), %rsi
    mov -72(%rbp), %rdx
    call .Ldot
    movapd %xmm0, %xmm2    # rr_new

    # beta = rr_new / rr
    divsd %xmm1, %xmm0     # beta in xmm0

    # p = r + beta * p
    mov -80(%rbp), %rdi    # r
    mov -88(%rbp), %rsi    # p
    mov -72(%rbp), %rdx
    call .Laxpy

    # rr = rr_new
    movapd %xmm2, %xmm1

    dec %rbx
    jnz .Lcg_loop

.Lcg_end_loop:
    movapd %xmm1, %xmm0    # return rr

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size cg, .-cg
