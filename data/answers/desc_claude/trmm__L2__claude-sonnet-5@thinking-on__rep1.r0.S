.text
.globl trmm
.type trmm,@function
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r8          # r8 = m
    movq %rsi, %r9          # r9 = n
    movq %rdx, %r10         # r10 = A base
    movq %rcx, %r11         # r11 = B base

    leaq (,%r9,8), %r12     # r12 = n*8  (B row stride in bytes)
    leaq (,%r8,8), %r13     # r13 = m*8  (A row stride in bytes)

    vbroadcastsd %xmm0, %ymm15   # ymm15 = {alpha,alpha,alpha,alpha}; xmm15 low = alpha

    xorq %rax, %rax         # i = 0
.Louter:
    cmpq %r8, %rax
    jge .Lend

    # row_i_ptr = B + i * (n*8)
    movq %rax, %rbx
    imulq %r12, %rbx
    addq %r11, %rbx          # rbx = &B[i][0]

    # k = i + 1
    leaq 1(%rax), %rcx

    # rdx = &A[k][i] = A + k*(m*8) + i*8
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %r10, %rdx
    leaq (%rdx,%rax,8), %rdx

    # rsi = &B[k][0] = B + k*(n*8)
    movq %rcx, %rsi
    imulq %r12, %rsi
    addq %r11, %rsi

.Linner:
    cmpq %r8, %rcx
    jge .Lscale

    vbroadcastsd (%rdx), %ymm14   # a_ki broadcast

    movq %rbx, %r14               # p_i (walks over row i)
    movq %rsi, %r15               # p_k (walks over row k)
    movq %r9, %rdi                # cnt = n

.Lvec4:
    cmpq $4, %rdi
    jl .Ltail_prep

    vmovupd (%r14), %ymm0
    vmovupd (%r15), %ymm1
    vmulpd %ymm14, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)

    addq $32, %r14
    addq $32, %r15
    subq $4, %rdi
    jmp .Lvec4

.Ltail_prep:
    testq %rdi, %rdi
    jz .Lk_next

.Ltail_loop:
    vmovsd (%r14), %xmm0
    vmovsd (%r15), %xmm1
    vmulsd %xmm14, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    addq $8, %r14
    addq $8, %r15
    decq %rdi
    jnz .Ltail_loop

.Lk_next:
    addq %r13, %rdx          # next A[k+1][i]
    addq %r12, %rsi          # next row (k+1) of B
    incq %rcx
    jmp .Linner

.Lscale:
    movq %rbx, %r14           # p_i
    movq %r9, %rdi              # cnt = n

.Lscale_vec4:
    cmpq $4, %rdi
    jl .Lscale_tail_prep

    vmovupd (%r14), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)

    addq $32, %r14
    subq $4, %rdi
    jmp .Lscale_vec4

.Lscale_tail_prep:
    testq %rdi, %rdi
    jz .Li_next

.Lscale_tail_loop:
    vmovsd (%r14), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)

    addq $8, %r14
    decq %rdi
    jnz .Lscale_tail_loop

.Li_next:
    incq %rax
    jmp .Louter

.Lend:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
