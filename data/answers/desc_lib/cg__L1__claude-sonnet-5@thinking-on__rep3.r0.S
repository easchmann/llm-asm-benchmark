    .section .rodata
    .align 8
.Lsix_const:
    .double 6.0

    .section .text
    .globl cg
    .type cg, @function
cg:
    mov 8(%rsp), %r11        # 7th arg: work pointer
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $120, %rsp

    mov %rdi, %r12            # nx
    mov %rsi, %r13            # ny
    mov %rdx, %r14            # nz
    mov %rcx, 40(%rsp)        # iters
    mov %r9, 8(%rsp)          # x_ptr
    mov %r8, 72(%rsp)         # b_ptr
    mov %r11, 16(%rsp)        # r_ptr = work

    movsd .Lsix_const(%rip), %xmm9

    # n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, 0(%rsp)         # n

    lea (%r11,%rax,8), %r10   # p_ptr = work + n*8
    mov %r10, 24(%rsp)
    lea (%r10,%rax,8), %r10   # q_ptr = p_ptr + n*8
    mov %r10, 32(%rsp)

    # stride_i = ny*nz*8 ; stride_j = nz*8
    mov %r13, %rax
    imul %r14, %rax
    shl $3, %rax
    mov %rax, 88(%rsp)        # stride_i
    mov %r14, %rax
    shl $3, %rax
    mov %rax, 96(%rsp)        # stride_j

    #### Pass 1: r = b - A(x); p = r; rr = r.r
    mov 8(%rsp), %r9          # S = x
    mov 72(%rsp), %r8         # b
    mov 16(%rsp), %r10        # r_ptr
    mov 24(%rsp), %r11        # p_ptr
    mov 88(%rsp), %rdx        # stride_i
    mov 96(%rsp), %rsi        # stride_j
    pxor %xmm8, %xmm8

    xor %rax, %rax
.Lp1_i:
    xor %rbx, %rbx
.Lp1_j:
    xor %rcx, %rcx
.Lp1_k:
    movsd (%r9), %xmm0
    mulsd %xmm9, %xmm0

    test %rax, %rax
    jz .Lp1_skip_im
    mov %r9, %r15
    sub %rdx, %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_im:
    lea 1(%rax), %rdi
    cmp %r12, %rdi
    jge .Lp1_skip_ip
    lea (%r9,%rdx,1), %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_ip:
    test %rbx, %rbx
    jz .Lp1_skip_jm
    mov %r9, %r15
    sub %rsi, %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_jm:
    lea 1(%rbx), %rdi
    cmp %r13, %rdi
    jge .Lp1_skip_jp
    lea (%r9,%rsi,1), %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_jp:
    test %rcx, %rcx
    jz .Lp1_skip_km
    movsd -8(%r9), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_km:
    lea 1(%rcx), %rdi
    cmp %r14, %rdi
    jge .Lp1_skip_kp
    movsd 8(%r9), %xmm2
    subsd %xmm2, %xmm0
.Lp1_skip_kp:
    movsd (%r8), %xmm1
    subsd %xmm0, %xmm1        # xmm1 = b - A(x)
    movsd %xmm1, (%r10)
    movsd %xmm1, (%r11)
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm8

    add $8, %r9
    add $8, %r8
    add $8, %r10
    add $8, %r11
    inc %rcx
    cmp %r14, %rcx
    jl .Lp1_k
    inc %rbx
    cmp %r13, %rbx
    jl .Lp1_j
    inc %rax
    cmp %r12, %rax
    jl .Lp1_i

    movsd %xmm8, 48(%rsp)     # rr

    #### Main loop
.Lmain_loop:
    mov 40(%rsp), %rax
    test %rax, %rax
    jz .Lmain_done
    dec %rax
    mov %rax, 40(%rsp)

    #### Pass 2: q = A(p); pq = p.q
    mov 24(%rsp), %r9         # S = p
    mov 32(%rsp), %r11        # q_ptr
    mov 88(%rsp), %rdx
    mov 96(%rsp), %rsi
    pxor %xmm8, %xmm8

    xor %rax, %rax
.Lp2_i:
    xor %rbx, %rbx
.Lp2_j:
    xor %rcx, %rcx
.Lp2_k:
    movsd (%r9), %xmm1
    movsd %xmm1, %xmm0
    mulsd %xmm9, %xmm0

    test %rax, %rax
    jz .Lp2_skip_im
    mov %r9, %r15
    sub %rdx, %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_im:
    lea 1(%rax), %rdi
    cmp %r12, %rdi
    jge .Lp2_skip_ip
    lea (%r9,%rdx,1), %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_ip:
    test %rbx, %rbx
    jz .Lp2_skip_jm
    mov %r9, %r15
    sub %rsi, %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_jm:
    lea 1(%rbx), %rdi
    cmp %r13, %rdi
    jge .Lp2_skip_jp
    lea (%r9,%rsi,1), %r15
    movsd (%r15), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_jp:
    test %rcx, %rcx
    jz .Lp2_skip_km
    movsd -8(%r9), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_km:
    lea 1(%rcx), %rdi
    cmp %r14, %rdi
    jge .Lp2_skip_kp
    movsd 8(%r9), %xmm2
    subsd %xmm2, %xmm0
.Lp2_skip_kp:
    movsd %xmm0, (%r11)       # q[idx] = A(p)[idx]
    mulsd %xmm0, %xmm1        # xmm1 = p[idx]*q[idx]
    addsd %xmm1, %xmm8

    add $8, %r9
    add $8, %r11
    inc %rcx
    cmp %r14, %rcx
    jl .Lp2_k
    inc %rbx
    cmp %r13, %rbx
    jl .Lp2_j
    inc %rax
    cmp %r12, %rax
    jl .Lp2_i

    movsd %xmm8, 64(%rsp)      # pq (temp in beta slot)

    movsd 48(%rsp), %xmm0      # rr
    movsd 64(%rsp), %xmm1      # pq
    divsd %xmm1, %xmm0         # alpha = rr/pq
    movsd %xmm0, 56(%rsp)      # alpha

    #### Pass 3: x += alpha*p ; r -= alpha*q ; rr_new = r.r
    mov 0(%rsp), %rcx          # n
    mov 8(%rsp), %r8           # x
    mov 24(%rsp), %r9          # p
    mov 16(%rsp), %r10         # r
    mov 32(%rsp), %r11         # q
    movsd 56(%rsp), %xmm10     # alpha
    pxor %xmm8, %xmm8

.Lp3_loop:
    test %rcx, %rcx
    jz .Lp3_done
    movsd (%r9), %xmm0
    mulsd %xmm10, %xmm0
    movsd (%r8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8)

    movsd (%r11), %xmm2
    mulsd %xmm10, %xmm2
    movsd (%r10), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r10)

    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm8

    add $8, %r8
    add $8, %r9
    add $8, %r10
    add $8, %r11
    dec %rcx
    jmp .Lp3_loop
.Lp3_done:
    movsd %xmm8, 64(%rsp)      # rr_new (temp in beta slot)

    movsd 64(%rsp), %xmm0      # rr_new
    movsd 48(%rsp), %xmm1      # rr (old)
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm0         # beta = rr_new/rr
    movsd %xmm0, 56(%rsp)      # beta (reuse alpha slot)
    movsd %xmm2, 48(%rsp)      # rr = rr_new

    #### Pass 4: p = r + beta*p
    mov 0(%rsp), %rcx
    mov 24(%rsp), %r9          # p
    mov 16(%rsp), %r10         # r
    movsd 56(%rsp), %xmm10     # beta

.Lp4_loop:
    test %rcx, %rcx
    jz .Lp4_done
    movsd (%r9), %xmm0
    mulsd %xmm10, %xmm0
    movsd (%r10), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9)

    add $8, %r9
    add $8, %r10
    dec %rcx
    jmp .Lp4_loop
.Lp4_done:

    jmp .Lmain_loop
.Lmain_done:

    movsd 48(%rsp), %xmm0
    add $120, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size cg, .-cg
