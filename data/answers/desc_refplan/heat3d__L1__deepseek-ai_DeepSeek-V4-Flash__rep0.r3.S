    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # total half-steps = 2 * tsteps
    addq %rdi, %rdi

    # r15 = 8 * n * n  (bytes per i-plane)
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # load 0.125 into ymm15
    vbroadcastsd .Lc125(%rip), %ymm15

    # r11 = 1 + ((n - 2) & -4)  -- vector end index exclusive
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    addq $1, %r11

.Lhalfstep_loop:
    # rdx = source, rcx = dest
    movq $1, %r8          # i = 1
.Li_loop:
    # Check i < n-1  (i.e., i <= n-2)
    movq %rsi, %rax
    decq %rax             # rax = n-1
    cmpq %r8, %rax
    jle .Lswap

    movq $1, %r9          # j = 1
.Lj_loop:
    # Check j < n-1
    movq %rsi, %rax
    decq %rax             # rax = n-1
    cmpq %r9, %rax
    jle .Lnext_i

    # compute source line pointer: rax = rdx + 8*((i*n + j)*n)
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rdx, %rax

    # r14 = dest same offset
    movq %rax, %r14
    subq %rdx, %r14
    addq %rcx, %r14

    # rbx = rax - r15 (i-1), rbp = rax + r15 (i+1)
    movq %rax, %rbx
    subq %r15, %rbx
    movq %rax, %rbp
    addq %r15, %rbp

    # r12 = rax - 8*n (j-1), r13 = rax + 8*n (j+1)
    movq %rsi, %r12
    shlq $3, %r12         # r12 = 8*n
    movq %rax, %r13
    addq %r12, %r13       # r13 = rax + 8*n
    subq %r12, %rax       # rax = rax - 8*n
    movq %rax, %r12       # r12 = rax - 8*n (j-1)
    addq %r12, %rax       # rax = original

    # k loop
    movq $1, %r10        # k = 1
.Lk_vec:
    cmpq %r11, %r10
    jge .Lk_scalar

    vmovupd (%rax,%r10,8), %ymm0       # center
    vmovupd (%rbp,%r10,8), %ymm1       # up (i+1)
    vmovupd (%rbx,%r10,8), %ymm2       # down (i-1)
    vmovupd (%r12,%r10,8), %ymm3       # left (j-1)
    vmovupd (%r13,%r10,8), %ymm4       # right (j+1)

    # d_i = up - 2*c + down
    vsubpd %ymm0, %ymm1, %ymm5
    vsubpd %ymm0, %ymm5, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5

    # d_j = right - 2*c + left
    vsubpd %ymm0, %ymm4, %ymm6
    vsubpd %ymm0, %ymm6, %ymm6
    vaddpd %ymm3, %ymm6, %ymm6

    # d_k = next - 2*c + prev
    vmovupd 8(%rax,%r10,8), %ymm1     # next (k+1)
    vmovupd -8(%rax,%r10,8), %ymm2    # prev (k-1)
    vsubpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3

    # result = c + 0.125*(d_i + d_j + d_k)
    vaddpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vmulpd %ymm15, %ymm5, %ymm5
    vaddpd %ymm0, %ymm5, %ymm5

    vmovupd %ymm5, (%r14,%r10,8)

    addq $4, %r10
    jmp .Lk_vec

.Lk_scalar:
    leaq -1(%rsi), %r11   # scalar upper bound = n-1
    cmpq %r11, %r10
    jge .Lnext_j

.Lk_scalar_loop:
    movsd (%rax,%r10,8), %xmm0
    movsd (%rbp,%r10,8), %xmm1
    movsd (%rbx,%r10,8), %xmm2
    movsd (%r12,%r10,8), %xmm3
    movsd (%r13,%r10,8), %xmm4
    movsd 8(%rax,%r10,8), %xmm5
    movsd -8(%rax,%r10,8), %xmm6

    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm2, %xmm1

    subsd %xmm0, %xmm4
    subsd %xmm0, %xmm4
    addsd %xmm3, %xmm4

    subsd %xmm0, %xmm5
    subsd %xmm0, %xmm5
    addsd %xmm6, %xmm5

    addsd %xmm1, %xmm4
    addsd %xmm5, %xmm4
    mulsd %xmm15, %xmm4
    addsd %xmm0, %xmm4

    movsd %xmm4, (%r14,%r10,8)

    incq %r10
    cmpq %r11, %r10
    jl .Lk_scalar_loop

.Lnext_j:
    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Lswap:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalfstep_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.Lc125:
    .double 0.125
