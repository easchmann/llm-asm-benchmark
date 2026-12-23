    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Allocate 16 bytes for local doubles alpha and beta
    subq $16, %rsp

    # Store alpha and beta
    movsd %xmm0, (%rsp)      # alpha
    movsd %xmm1, 8(%rsp)     # beta

    # Set up constant sizes
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl

    # Keep tmp and A as passed
    movq %r8, %r8            # tmp
    movq %r9, %r9            # A

    # Load B, C, D from the stack
    # After 6 pushes (48 bytes) and sub $16 (total 64 bytes),
    # original stack args are at: +72, +80, +88
    movq 72(%rsp), %r10      # B
    movq 80(%rsp), %r11      # C
    movq 88(%rsp), %rbp      # D

    # -----------------------------------------------------------------
    # 1. Zero out tmp (ni * nj elements)
    # -----------------------------------------------------------------
    movq %r12, %rax
    imulq %r13, %rax          # rax = ni * nj
    testq %rax, %rax
    jz .Lzero_done
    movq %r8, %rdi            # pointer to tmp
    movq %rax, %rcx           # count
.Lzero_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lzero_loop
.Lzero_done:

    # -----------------------------------------------------------------
    # 2. Compute tmp = A * B (scalar triple loop)
    #    for i: for k: for j: tmp[i][j] += A[i][k] * B[k][j]
    # -----------------------------------------------------------------
    movq $0, %rbx             # i = 0
.Li_loop1:
    cmpq %r12, %rbx
    jae .Lend_i1
    movq $0, %rdx             # k = 0
.Lk_loop1:
    cmpq %r14, %rdx
    jae .Lend_k1
    # a_val = A[i*nk + k]
    movq %rbx, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    movsd (%r9,%rax,8), %xmm0
    # inner loop over j
    movq $0, %rcx             # j = 0
.Lj_loop1:
    cmpq %r13, %rcx
    jae .Lend_j1
    # tmp index = i*nj + j
    movq %rbx, %rsi
    imulq %r13, %rsi
    addq %rcx, %rsi
    # B index = k*nj + j
    movq %rdx, %rdi
    imulq %r13, %rdi
    addq %rcx, %rdi
    # tmp[i][j] += a_val * B[k][j]
    movsd (%r10,%rdi,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%rsi,8)
    incq %rcx
    jmp .Lj_loop1
.Lend_j1:
    incq %rdx
    jmp .Lk_loop1
.Lend_k1:
    incq %rbx
    jmp .Li_loop1
.Lend_i1:

    # -----------------------------------------------------------------
    # 3. Scale tmp by alpha: tmp[i][j] *= alpha
    # -----------------------------------------------------------------
    movsd (%rsp), %xmm3       # alpha
    movq $0, %rbx
.Li_scale:
    cmpq %r12, %rbx
    jae .Lend_i_scale
    movq $0, %rcx
.Lj_scale:
    cmpq %r13, %rcx
    jae .Lend_j_scale
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    incq %rcx
    jmp .Lj_scale
.Lend_j_scale:
    incq %rbx
    jmp .Li_scale
.Lend_i_scale:

    # -----------------------------------------------------------------
    # 4. Compute D = beta * D + tmp * C
    #    for i: for l: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    # -----------------------------------------------------------------
    movsd 8(%rsp), %xmm3      # beta
    movq $0, %rbx             # i = 0
.Li_final:
    cmpq %r12, %rbx
    jae .Lend_i_final
    movq $0, %rdx             # l = 0
.Ll_final:
    cmpq %r15, %rdx
    jae .Lend_l_final
    # sum = 0.0
    xorpd %xmm0, %xmm0
    movq $0, %rcx             # j = 0
.Lj_final:
    cmpq %r13, %rcx
    jae .Lend_j_final
    # tmp index = i*nj + j
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1     # tmp_val
    # C index = j*nl + l
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    mulsd (%r11,%rax,8), %xmm1    # tmp_val * C[j][l]
    addsd %xmm1, %xmm0            # sum += ...
    incq %rcx
    jmp .Lj_final
.Lend_j_final:
    # D index = i*nl + l
    movq %rbx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    movsd (%rbp,%rax,8), %xmm2    # D[i][l]
    mulsd %xmm3, %xmm2            # beta * D[i][l]
    addsd %xmm2, %xmm0            # + sum
    movsd %xmm0, (%rbp,%rax,8)    # store back
    incq %rdx
    jmp .Ll_final
.Lend_l_final:
    incq %rbx
    jmp .Li_final
.Lend_i_final:

    # -----------------------------------------------------------------
    # Epilogue: restore regs and return
    # -----------------------------------------------------------------
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
