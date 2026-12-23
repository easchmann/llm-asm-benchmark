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

# ------------------------------------------------------------
# Subroutine: stencil application (scalar)
# Arguments: rdi = u, rsi = out, rdx = nx, rcx = ny, r8 = nz, r9 = stride_i
# Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0, xmm1, xmm7
# ------------------------------------------------------------
.type .Lstencil, @function
.Lstencil:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp

    mov %rdi, -8(%rbp)    # u_base
    mov %rsi, -16(%rbp)   # out_base
    mov %rdx, -24(%rbp)   # nx
    mov %rcx, -32(%rbp)   # ny
    mov %r8,  -40(%rbp)   # nz
    mov %r9,  -48(%rbp)   # stride_i
    mov %r8,  -56(%rbp)   # stride_j = nz

    movsd .LC6(%rip), %xmm7   # 6.0

    # Save callee-saved registers we use for loops
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    xor %rbx, %rbx            # i = 0
.Lstencil_i_loop:
    cmp -24(%rbp), %rbx
    jge .Lstencil_i_end

    xor %r12, %r12            # j = 0
.Lstencil_j_loop:
    cmp -32(%rbp), %r12
    jge .Lstencil_j_end

    xor %r13, %r13            # k = 0
.Lstencil_k_loop:
    cmp -40(%rbp), %r13
    jge .Lstencil_k_end

    # Compute linear index: idx = i*stride_i + j*stride_j + k
    mov %rbx, %rax
    imul -48(%rbp), %rax      # i*stride_i
    mov %r12, %rcx
    imul -56(%rbp), %rcx      # j*stride_j
    add %rax, %rcx
    add %r13, %rcx            # idx
    lea (%rdi,%rcx,8), %r14   # u_ptr
    lea (%rsi,%rcx,8), %r15   # out_ptr

    # center = u_ptr[0]
    movsd (%r14), %xmm0
    mulsd %xmm7, %xmm0        # 6*center

    # left neighbor (k-1)
    test %r13, %r13
    jz .Lstencil_no_left
    movsd -8(%r14), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_left:

    # right neighbor (k+1)
    mov -40(%rbp), %rax
    dec %rax
    cmp %r13, %rax
    jl .Lstencil_no_right
    movsd 8(%r14), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_right:

    # up neighbor (j-1) -> stride_j
    test %r12, %r12
    jz .Lstencil_no_up
    mov -56(%rbp), %rax
    movsd (%r14,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_up:

    # down neighbor (j+1)
    mov -32(%rbp), %rax
    dec %rax
    cmp %r12, %rax
    jl .Lstencil_no_down
    mov -56(%rbp), %rax
    movsd (%r14,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_down:

    # front neighbor (i-1) -> stride_i
    test %rbx, %rbx
    jz .Lstencil_no_front
    mov -48(%rbp), %rax
    movsd (%r14,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_front:

    # back neighbor (i+1)
    mov -24(%rbp), %rax
    dec %rax
    cmp %rbx, %rax
    jl .Lstencil_no_back
    mov -48(%rbp), %rax
    movsd (%r14,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lstencil_no_back:

    movsd %xmm0, (%r15)

    inc %r13
    jmp .Lstencil_k_loop
.Lstencil_k_end:

    inc %r12
    jmp .Lstencil_j_loop
.Lstencil_j_end:

    inc %rbx
    jmp .Lstencil_i_loop
.Lstencil_i_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx

    leave
    ret
.size .Lstencil, .-.Lstencil

# ------------------------------------------------------------
# Subroutine: copy n doubles from src (rdi) to dest (rsi), rdx = n
# Clobbers: rax, rcx, rdi, rsi, rdx, ymm0
# ------------------------------------------------------------
.type .Lcopy, @function
.Lcopy:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %rax

    test %rax, %rax
    jz .Lcopy_done

    cmp $4, %rax
    jl .Lcopy_scalar

    mov %rax, %rcx
    shr $2, %rcx
.Lcopy_vec_loop:
    vmovupd (%rbx), %ymm0
    vmovupd %ymm0, (%r12)
    add $32, %rbx
    add $32, %r12
    dec %rcx
    jnz .Lcopy_vec_loop

    and $3, %rax
.Lcopy_scalar:
    test %rax, %rax
    jz .Lcopy_done
.Lcopy_scalar_loop:
    movsd (%rbx), %xmm0
    movsd %xmm0, (%r12)
    add $8, %rbx
    add $8, %r12
    dec %rax
    jnz .Lcopy_scalar_loop

.Lcopy_done:
    vzeroupper
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size .Lcopy, .-.Lcopy

# ------------------------------------------------------------
# Subroutine: y = alpha*x + y
# xmm0 = alpha, rdi = x, rsi = y, rdx = n
# Clobbers: rax, rcx, rdi, rsi, rdx, ymm0, ymm1, ymm2
# ------------------------------------------------------------
.type .Laxpy, @function
.Laxpy:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12

    vbroadcastsd %xmm0, %ymm0   # alpha in ymm0

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %rax

    test %rax, %rax
    jz .Laxpy_done

    cmp $4, %rax
    jl .Laxpy_scalar

    mov %rax, %rcx
    shr $2, %rcx
.Laxpy_vec_loop:
    vmovupd (%rbx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r12), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12)
    add $32, %rbx
    add $32, %r12
    dec %rcx
    jnz .Laxpy_vec_loop

    and $3, %rax
.Laxpy_scalar:
    test %rax, %rax
    jz .Laxpy_done
.Laxpy_scalar_loop:
    movsd (%rbx), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r12), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r12)
    add $8, %rbx
    add $8, %r12
    dec %rax
    jnz .Laxpy_scalar_loop

.Laxpy_done:
    vzeroupper
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size .Laxpy, .-.Laxpy

# ------------------------------------------------------------
# Subroutine: dot product of a (rdi) and b (rsi), length n (rdx), returns sum in xmm0
# Clobbers: rax, rcx, rdi, rsi, rdx, rbx, r12, ymm0-ymm4, xmm0, xmm1
# ------------------------------------------------------------
.type .Ldot, @function
.Ldot:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov %rdi, %rbx
    mov %rsi, %r12
    mov %rdx, %r13

    test %r13, %r13
    jz .Ldot_scalar_only

    cmp $16, %r13
    jl .Ldot_scalar_only

    mov %r13, %rax
    shr $4, %rax
.Ldot_vec_loop:
    vmovupd (%rbx), %ymm4
    vmovupd (%r12), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rbx), %ymm4
    vmovupd 32(%r12), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rbx), %ymm4
    vmovupd 64(%r12), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rbx), %ymm4
    vmovupd 96(%r12), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    add $128, %rbx
    add $128, %r12
    dec %rax
    jnz .Ldot_vec_loop

    # Remainder: process in chunks of 4
    mov %r13, %rax
    and $15, %rax
    shr $2, %rax
    jz .Ldot_scalar_rem
.Ldot_rem_vec:
    vmovupd (%rbx), %ymm4
    vmovupd (%r12), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    add $32, %rbx
    add $32, %r12
    dec %rax
    jnz .Ldot_rem_vec

.Ldot_scalar_rem:
    # Scalar remainder (0-3 elements)
    mov %r13, %rax
    and $3, %rax
    jz .Ldot_sum
.Ldot_scalar_loop:
    movsd (%rbx), %xmm4
    movsd (%r12), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    add $8, %rbx
    add $8, %r12
    dec %rax
    jnz .Ldot_scalar_loop
    jmp .Ldot_sum

.Ldot_scalar_only:
    vxorpd %xmm0, %xmm0, %xmm0
    mov %r13, %rax
    test %rax, %rax
    jz .Ldot_sum
.Ldot_scalar_only_loop:
    movsd (%rbx), %xmm4
    movsd (%r12), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    add $8, %rbx
    add $8, %r12
    dec %rax
    jnz .Ldot_scalar_only_loop

.Ldot_sum:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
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
    sub $88, %rsp          # Local variables (11 slots * 8)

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

    # Set up work pointers: r = work, p = r + N, q = p + N
    mov -56(%rbp), %rax
    mov %rax, -80(%rbp)    # r
    lea (%rax,%rax,8), %rcx   # This is wrong! Need N*8.
    # Let's do it properly:
    mov -72(%rbp), %rcx    # N
    lea (%rax,%rcx,8), %rdx
    mov %rdx, -88(%rbp)    # p
    lea (%rdx,%rcx,8), %rdx
    mov %rdx, -96(%rbp)    # q

    mov -32(%rbp), %rbx    # iters loop counter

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
    movapd %xmm0, %xmm1    # rr in xmm1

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
    divsd %xmm2, %xmm0     # alpha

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
    divsd %xmm1, %xmm0     # beta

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

    add $88, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size cg, .-cg
