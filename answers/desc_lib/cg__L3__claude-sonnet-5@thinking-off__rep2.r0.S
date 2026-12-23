.text
.globl cg
.type cg,@function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Args at entry: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x
# 7th arg 'work' is on the stack at [rsp+8] at entry.

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes = 48 bytes. work (7th arg) was at [rsp_entry+8];
    # rsp_entry = rsp_now + 48 => work at [rsp_now+56]
    mov 56(%rsp), %rax        # work
    sub $80, %rsp             # local scratch area

    # Local stack layout (relative to current rsp):
    #  0: nx
    #  8: ny
    # 16: nz
    # 24: n           (nx*ny*nz)
    # 32: b
    # 40: x
    # 48: iters
    # 56: ny*nz        (stride for i)
    # 64: rr_old
    # 72: pAp

    mov %rdi, 0(%rsp)      # nx
    mov %rsi, 8(%rsp)      # ny
    mov %rdx, 16(%rsp)     # nz
    mov %rcx, 48(%rsp)     # iters
    mov %r8,  32(%rsp)     # b
    mov %r9,  40(%rsp)     # x
    mov %rax, %r15         # work pointer

    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, 24(%rsp)     # n

    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, 56(%rsp)     # ny*nz (stride for i)

    mov 24(%rsp), %rax     # n
    mov %r15, %r13         # r_arr
    lea (%r15,%rax,8), %r14    # p_arr
    lea (%r14,%rax,8), %r12    # Ap_arr

    # ---- Ap_arr (temp) = A*x ----
    mov 40(%rsp), %rdi     # x
    mov %r12, %rsi         # dst
    call cg_apply_laplacian

    # r = b - A*x ; p = r
    mov 24(%rsp), %rcx     # n
    mov 32(%rsp), %rax     # b
    mov %r12, %rdx         # A*x
    mov %r13, %rsi         # r_arr dest
    xor %r8, %r8
.init_r_loop:
    cmp %rcx, %r8
    jge .init_r_done
    movsd (%rax,%r8,8), %xmm0
    movsd (%rdx,%r8,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r8,8)
    movsd %xmm0, (%r14,%r8,8)   # p = r
    inc %r8
    jmp .init_r_loop
.init_r_done:

    mov %r13, %rdi
    mov %r13, %rsi
    mov 24(%rsp), %rcx
    call cg_dot
    movsd %xmm0, 64(%rsp)       # rr_old

    mov 48(%rsp), %r9
    xor %rax, %rax
    cmp %r9, %rax
    jge .done_loop

.iter_loop:
    mov %r14, %rdi
    mov %r12, %rsi
    call cg_apply_laplacian

    mov %r14, %rdi
    mov %r12, %rsi
    mov 24(%rsp), %rcx
    call cg_dot
    movsd %xmm0, 72(%rsp)       # pAp

    movsd 64(%rsp), %xmm0
    movsd 72(%rsp), %xmm1
    divsd %xmm1, %xmm0          # alpha
    movsd %xmm0, %xmm3

    mov 24(%rsp), %rcx
    mov 40(%rsp), %rdi
    mov %r14, %rsi
    mov %r13, %rdx
    mov %r12, %r8
    xor %r11, %r11
.update_xr_loop:
    cmp %rcx, %r11
    jge .update_xr_done
    movsd (%rsi,%r11,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%rdi,%r11,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi,%r11,8)

    movsd (%r8,%r11,8), %xmm6
    mulsd %xmm3, %xmm6
    movsd (%rdx,%r11,8), %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm7, (%rdx,%r11,8)
    inc %r11
    jmp .update_xr_loop
.update_xr_done:

    mov %r13, %rdi
    mov %r13, %rsi
    mov 24(%rsp), %rcx
    call cg_dot
    movsd %xmm0, %xmm1

    movsd 64(%rsp), %xmm0
    movsd %xmm1, %xmm2
    divsd %xmm0, %xmm2          # beta
    movsd %xmm1, 64(%rsp)       # rr_old = rr_new

    mov 24(%rsp), %rcx
    mov %r13, %rsi
    mov %r14, %rdi
    xor %r11, %r11
.update_p_loop:
    cmp %rcx, %r11
    jge .update_p_done
    movsd (%rdi,%r11,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rsi,%r11,8), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdi,%r11,8)
    inc %r11
    jmp .update_p_loop
.update_p_done:

    dec %r9
    jnz .iter_loop

.done_loop:
    movsd 64(%rsp), %xmm0

    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size cg, .-cg

# -----------------------------------------------------------------------
# void cg_apply_laplacian(double *src /*rdi*/, double *dst /*rsi*/)
# Reads nx,ny,nz,ny*nz from caller's (cg's) stack frame.
# Called via 'call' only (no extra pushes before the call), so at entry
# [rsp+0] is the return address and [rsp+8..] mirrors cg's frame.
# -----------------------------------------------------------------------
.type cg_apply_laplacian,@function
cg_apply_laplacian:
    mov 8(%rsp), %rax      # nx
    mov 16(%rsp), %rcx     # ny
    mov 24(%rsp), %rdx     # nz
    mov 64(%rsp), %r8      # ny*nz stride
    push %rbx
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rax, %r9          # nx
    mov %rcx, %r10         # ny
    mov %rdx, %r11         # nz
    mov %r8,  %r12         # stride = ny*nz

    xor %rbx, %rbx          # i = 0
.lap_i_loop:
    cmp %r9, %rbx
    jge .lap_i_done
    xor %r13, %r13          # j = 0
.lap_j_loop:
    cmp %r10, %r13
    jge .lap_j_done
    xor %r14, %r14          # k = 0

    mov %rbx, %rax
    imul %r12, %rax
    mov %r13, %rcx
    imul %r11, %rcx
    add %rcx, %rax
    mov %rax, %r15          # base idx at k=0

.lap_k_loop:
    cmp %r11, %r14
    jge .lap_k_done

    mov %r15, %rax
    add %r14, %rax

    movsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1          # xmm1 = 6*center

    test %rbx, %rbx
    jz .skip_im1
    mov %rax, %rcx
    sub %r12, %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_im1:
    mov %rbx, %rcx
    inc %rcx
    cmp %r9, %rcx
    jge .skip_ip1
    mov %rax, %rcx
    add %r12, %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_ip1:
    test %r13, %r13
    jz .skip_jm1
    mov %rax, %rcx
    sub %r11, %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_jm1:
    mov %r13, %rcx
    inc %rcx
    cmp %r10, %rcx
    jge .skip_jp1
    mov %rax, %rcx
    add %r11, %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_jp1:
    test %r14, %r14
    jz .skip_km1
    mov %rax, %rcx
    dec %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_km1:
    mov %r14, %rcx
    inc %rcx
    cmp %r11, %rcx
    jge .skip_kp1
    mov %rax, %rcx
    inc %rcx
    movsd (%rdi,%rcx,8), %xmm2
    subsd %xmm2, %xmm1
.skip_kp1:

    movsd %xmm1, (%rsi,%rax,8)

    inc %r14
    jmp .lap_k_loop
.lap_k_done:
    inc %r13
    jmp .lap_j_loop
.lap_j_done:
    inc %rbx
    jmp .lap_i_loop
.lap_i_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    ret
.size cg_apply_laplacian, .-cg_apply_laplacian

# -----------------------------------------------------------------------
# double cg_dot(double *a /*rdi*/, double *b /*rsi*/, long n /*rcx*/)
# returns sum a[i]*b[i] in xmm0
# -----------------------------------------------------------------------
.type cg_dot,@function
cg_dot:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    cmp %rcx, %rax
    jge .dot_done
.dot_loop:
    movsd (%rdi,%rax,8), %xmm1
    movsd (%rsi,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    cmp %rcx, %rax
    jl .dot_loop
.dot_done:
    ret
.size cg_dot, .-cg_dot
