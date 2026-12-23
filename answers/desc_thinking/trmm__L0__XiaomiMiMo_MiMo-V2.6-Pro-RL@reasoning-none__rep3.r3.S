    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rcx,  %rbx        # rbx = A
    movq %r8,   %r15        # r15 = B
    movq %rdi,  %r12        # r12 = m
    movq %rsi,  %r13        # r13 = n

    imulq %rsi, %r13        # r13 = n*8 (B row stride in bytes)
    imulq %rdi, %r12        # r12 = m*8 (A row stride in bytes)

    # broadcast alpha: xmm0[0] -> all 4 doubles of ymm15
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm15, %ymm15

    xorq %r9, %r9           # i = 0
.Li_loop:
    cmpq %rdi, %r9
    jge .L_done

    # r10 = &A[i+1][i]
    leaq (%r9,%r9,2), %rax
    leaq (%rax,%rax,2), %rax   # rax = (i+1)*... hmm not used; simpler below
    # A[(i+1)*m + i] = (i+1)*m*8 + i*8
    leaq 1(%r9), %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%rbx,%rax,8), %r10

    # r11 = &B[i][0]
    imulq %r9, %r13, %rax
    leaq (%r15,%rax), %r11

    # r14 = column counter for j loop
    xorq %r14, %r14

.Lj_loop:
    cmpq %rsi, %r14
    jge .Lj_next

    # rdx = &B[i][j]
    leaq (%r11,%r14,8), %rdx
    # rdi = &B[i+1][j]  (SSE vector load base)
    leaq (%rdx,%r13), %rdi

    # rcx = k loop index (k = i+1)
    leaq 1(%r9), %rcx

.Lk_loop:
    movsd (%rdx), %xmm1        # B[i][j]
    vmovsd (%r10), %xmm2       # A[k][i]
    vmovsd (%rdi), %xmm3       # B[k][j]
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    addq  %r12, %r10           # A row advance
    addq  %r13, %rdi           # B row advance
    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Lk_loop

    # scale result by alpha
    vmovsd (%rdx), %xmm1
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)

    incq  %r14
    jmp   .Lj_loop

.Lj_next:
    incq %r9
    jmp .Li_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
