    .text
    .globl mm3

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $72, %rsp

    # save arguments
    movq  %r9, -8(%rbp)          # E
    movq  16(%rbp), %rax
    movq  %rax, -16(%rbp)        # A
    movq  24(%rbp), %rax
    movq  %rax, -24(%rbp)        # B
    movq  32(%rbp), %rax
    movq  %rax, -32(%rbp)        # F
    movq  40(%rbp), %rax
    movq  %rax, -40(%rbp)        # C
    movq  48(%rbp), %rax
    movq  %rax, -48(%rbp)        # D
    movq  56(%rbp), %rax
    movq  %rax, -56(%rbp)        # G

    # sizes
    movq  %rdi, %r12             # ni
    movq  %rsi, %r13             # nj
    movq  %rdx, %r14             # nk
    movq  %rcx, %r15             # nl
    movq  %r8,  %rbx             # nm

    # E = A * B    (ni x nj = ni x nk * nk x nj)
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r14, %rdx
    movq  -8(%rbp), %rcx         # E
    movq  -16(%rbp), %r8         # A
    movq  -24(%rbp), %r9         # B
    call  .Lmatmul

    # F = C * D    (nj x nl = nj x nm * nm x nl)
    movq  %r13, %rdi
    movq  %r15, %rsi
    movq  %rbx, %rdx
    movq  -32(%rbp), %rcx        # F
    movq  -40(%rbp), %r8         # C
    movq  -48(%rbp), %r9         # D
    call  .Lmatmul

    # G = E * F    (ni x nl = ni x nj * nj x nl)
    movq  %r12, %rdi
    movq  %r15, %rsi
    movq  %r13, %rdx
    movq  -56(%rbp), %rcx        # G
    movq  -8(%rbp), %r8          # E
    movq  -32(%rbp), %r9         # F
    call  .Lmatmul

    # epilogue
    addq  $72, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    vzeroupper
    ret

# ---------------------------------------------------------------------
# .Lmatmul:  R = L * Rt
# inputs: rdi = M, rsi = N, rdx = K, rcx = R, r8 = L, r9 = Rt
# R is M x N, L is M x K, Rt is K x N (row-major)
# uses SSE2/AVX2
# ---------------------------------------------------------------------
.Lmatmul:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12             # M
    movq  %rsi, %r13             # N
    movq  %rdx, %r14             # K
    movq  %rcx, %r15             # R
    movq  %r8,  %rbx             # L
    movq  %r9,  %r8              # Rt

    xorq  %r10, %r10             # i = 0
.Lmatmul_i_loop:
    cmpq  %r12, %r10
    jge   .Lmatmul_done

    # row pointer: R + i*N
    movq  %r13, %rax
    imulq %r10, %rax
    shlq  $3, %rax
    addq  %r15, %rax
    movq  %rax, %rsi

    # zero row
    vxorpd %ymm0, %ymm0, %ymm0
    movq  %r13, %rdx
    shrq  $2, %rdx               # vec_count = N/4
    testq %rdx, %rdx
    jz    .Lmatmul_zero_tail
    xorl  %ecx, %ecx
.Lmatmul_zero_vec:
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq  $4, %rcx
    decq  %rdx
    jnz   .Lmatmul_zero_vec
.Lmatmul_zero_tail:
    movq  %r13, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    jz    .Lmatmul_k_start
.Lmatmul_zero_tail_loop:
    vmovsd %xmm0, (%rsi,%rcx,8)
    incq  %rcx
    decq  %rdx
    jnz   .Lmatmul_zero_tail_loop

.Lmatmul_k_start:
    # save vector count and tail count
    movq  %r13, %rdx
    shrq  $2, %rdx
    movq  %rdx, %rbp             # vec_count
    movq  %r13, %rdx
    andq  $3, %rdx
    movq  %rdx, %r9              # tail_count

    xorq  %r11, %r11             # k = 0
.Lmatmul_k_loop:
    cmpq  %r14, %r11
    jge   .Lmatmul_next_i

    # scalar = L[i][k]
    movq  %r14, %rax
    imulq %r10, %rax
    addq  %r11, %rax
    shlq  $3, %rax
    addq  %rbx, %rax
    vbroadcastsd (%rax), %ymm1

    # rt_row = Rt[k][0]
    movq  %r13, %rax
    imulq %r11, %rax
    shlq  $3, %rax
    addq  %r8, %rax

    # vector loop over columns
    xorl  %edi, %edi             # j = 0
    testq %rbp, %rbp
    jz    .Lmatmul_tail_all
    movq  %rbp, %rcx
.Lmatmul_vec_loop:
    vmovupd (%rax,%rdi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%rsi,%rdi,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rdi,8)
    addq  $4, %rdi
    decq  %rcx
    jnz   .Lmatmul_vec_loop

.Lmatmul_tail_all:
    testq %r9, %r9
    jz    .Lmatmul_k_inc
    movq  %r9, %rcx
.Lmatmul_tail_loop:
    vmovsd (%rax,%rdi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rsi,%rdi,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rsi,%rdi,8)
    incq  %rdi
    decq  %rcx
    jnz   .Lmatmul_tail_loop

.Lmatmul_k_inc:
    incq  %r11
    jmp   .Lmatmul_k_loop

.Lmatmul_next_i:
    incq  %r10
    jmp   .Lmatmul_i_loop

.Lmatmul_done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    vzeroupper
    ret
