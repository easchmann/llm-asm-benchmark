# cg.S
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Conjugate gradient for the 7-point Laplacian on an nx*ny*nz grid
# with zero Dirichlet boundary conditions.
#
# Register usage inside cg (persistent across internal "call"s):
#   rbx = nx
#   rbp = ny
#   r12 = nz
#   r13 = r_ptr   (work + 0)
#   r14 = p_ptr   (work + n)
#   r15 = x_ptr
#   0(%rsp)  = Ap_ptr (work + 2n)
#   8(%rsp)  = iters remaining counter
#   16(%rsp) = b_ptr (saved because %r8 is clobbered by .L_applyA)
#   xmm15 = constant 6.0
#   xmm14 = rr   (current r^T r)
#   xmm10..xmm13 = temporaries (not held across calls, but harmless)
#
# Internal helper .L_applyA(rsi=src, rdi=dst): dst = A*src
#   clobbers rax,rcx,rdx,r8,r9,r10,r11,rsi,rdi,xmm0,xmm1
# Internal helper .L_dot(rsi=a, rdi=b, rcx=count) -> xmm0 = a.b
#   clobbers rsi,rdi,rcx,xmm0,xmm1,xmm2

    .section .rodata
    .align 8
.Lconst6:
    .double 6.0

    .text
    .globl cg
    .type cg,@function
cg:
    movq 8(%rsp), %r10        # 7th arg: work pointer (before prologue)

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    mov %rdi, %rbx             # nx
    mov %rsi, %rbp             # ny
    mov %rdx, %r12             # nz
    mov %rcx, 8(%rsp)          # iters counter
    mov %r9, %r15               # x_ptr
    mov %r8, 16(%rsp)            # save b_ptr (r8 is clobbered by .L_applyA)
    mov %r10, %r13              # r_ptr = work

    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax              # rax = n = nx*ny*nz
    leaq (%r10,%rax,8), %r14      # p_ptr  = work + n
    leaq (%r14,%rax,8), %rdx      # Ap_ptr = work + 2n
    mov %rdx, 0(%rsp)

    movsd .Lconst6(%rip), %xmm15

    # ---- Ap_buf = A * x0 ----
    mov %r15, %rsi
    mov 0(%rsp), %rdi
    call .L_applyA

    # ---- r = b - Ap_buf ----
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov 16(%rsp), %rsi          # b_ptr
    mov 0(%rsp), %rdx
    mov %r13, %rdi
.L_init_r:
    test %rcx, %rcx
    jz .L_init_r_done
    movsd (%rsi), %xmm0
    movsd (%rdx), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdx
    add $8, %rdi
    dec %rcx
    jmp .L_init_r
.L_init_r_done:

    # ---- p = r ----
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r13, %rsi
    mov %r14, %rdi
.L_copy:
    test %rcx, %rcx
    jz .L_copy_done
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jmp .L_copy
.L_copy_done:

    # ---- rr = r.r ----
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r13, %rsi
    mov %r13, %rdi
    call .L_dot
    movsd %xmm0, %xmm14

.L_main_loop:
    mov 8(%rsp), %rax
    test %rax, %rax
    jz .L_main_done
    dec %rax
    mov %rax, 8(%rsp)

    # Ap = A * p
    mov %r14, %rsi
    mov 0(%rsp), %rdi
    call .L_applyA

    # pAp = p.Ap
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r14, %rsi
    mov 0(%rsp), %rdi
    call .L_dot
    movsd %xmm0, %xmm13

    # alpha = rr / pAp
    movsd %xmm14, %xmm12
    divsd %xmm13, %xmm12

    # x += alpha*p ; r -= alpha*Ap
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r14, %rsi              # p
    mov %r15, %rdi              # x
    mov 0(%rsp), %rdx            # Ap
    mov %r13, %r8                 # r
.L_update1:
    test %rcx, %rcx
    jz .L_update1_done
    movsd (%rsi), %xmm0
    mulsd %xmm12, %xmm0
    movsd (%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)

    movsd (%rdx), %xmm0
    mulsd %xmm12, %xmm0
    movsd (%r8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r8)

    add $8, %rsi
    add $8, %rdi
    add $8, %rdx
    add $8, %r8
    dec %rcx
    jmp .L_update1
.L_update1_done:

    # rr_new = r.r
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r13, %rsi
    mov %r13, %rdi
    call .L_dot
    movsd %xmm0, %xmm11

    # beta = rr_new / rr_old
    movsd %xmm11, %xmm10
    divsd %xmm14, %xmm10

    # p = r + beta*p
    mov %rbx, %rax
    imul %rbp, %rax
    imul %r12, %rax
    mov %rax, %rcx
    mov %r13, %rsi              # r
    mov %r14, %rdi              # p
.L_update2:
    test %rcx, %rcx
    jz .L_update2_done
    movsd (%rdi), %xmm0
    mulsd %xmm10, %xmm0
    movsd (%rsi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jmp .L_update2
.L_update2_done:

    movsd %xmm11, %xmm14

    jmp .L_main_loop
.L_main_done:

    movsd %xmm14, %xmm0

    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# ---------------------------------------------------------------
# .L_applyA: dst[idx] = 6*src[idx] - sum of in-grid neighbors
# in:  rsi = src, rdi = dst
# uses (read-only): rbx = nx, rbp = ny, r12 = nz, xmm15 = 6.0
# clobbers: rax,rcx,rdx,r8,r9,r10,r11,xmm0,xmm1, rsi, rdi
# ---------------------------------------------------------------
.L_applyA:
    mov %rbp, %rax
    imul %r12, %rax             # rax = ny*nz
    leaq (,%rax,8), %r8          # planeBytes
    mov %r12, %r9
    shl $3, %r9                   # rowBytes = nz*8

    xor %r10, %r10                # i = 0
.L_aA_i:
    cmp %rbx, %r10
    jge .L_aA_i_end
    xor %r11, %r11                 # j = 0
.L_aA_j:
    cmp %rbp, %r11
    jge .L_aA_j_end
    xor %rcx, %rcx                  # k = 0
.L_aA_k:
    cmp %r12, %rcx
    jge .L_aA_k_end

    movsd (%rsi), %xmm0
    mulsd %xmm15, %xmm0

    test %rcx, %rcx
    jz .L_aA_skip_km
    movsd -8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_km:
    leaq 1(%rcx), %rax
    cmp %r12, %rax
    jge .L_aA_skip_kp
    movsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_kp:

    test %r11, %r11
    jz .L_aA_skip_jm
    mov %rsi, %rax
    sub %r9, %rax
    movsd (%rax), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_jm:
    leaq 1(%r11), %rax
    cmp %rbp, %rax
    jge .L_aA_skip_jp
    mov %rsi, %rdx
    add %r9, %rdx
    movsd (%rdx), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_jp:

    test %r10, %r10
    jz .L_aA_skip_im
    mov %rsi, %rax
    sub %r8, %rax
    movsd (%rax), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_im:
    leaq 1(%r10), %rax
    cmp %rbx, %rax
    jge .L_aA_skip_ip
    mov %rsi, %rdx
    add %r8, %rdx
    movsd (%rdx), %xmm1
    subsd %xmm1, %xmm0
.L_aA_skip_ip:

    movsd %xmm0, (%rdi)

    add $8, %rsi
    add $8, %rdi
    inc %rcx
    jmp .L_aA_k
.L_aA_k_end:
    inc %r11
    jmp .L_aA_j
.L_aA_j_end:
    inc %r10
    jmp .L_aA_i
.L_aA_i_end:
    ret

# ---------------------------------------------------------------
# .L_dot: xmm0 = sum_i a[i]*b[i]
# in: rsi = a, rdi = b, rcx = count
# clobbers: rsi, rdi, rcx, xmm0, xmm1, xmm2
# ---------------------------------------------------------------
.L_dot:
    xorpd %xmm2, %xmm2
.L_dot_loop:
    test %rcx, %rcx
    jz .L_dot_done
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jmp .L_dot_loop
.L_dot_done:
    movsd %xmm2, %xmm0
    ret

    .size cg, .-cg
