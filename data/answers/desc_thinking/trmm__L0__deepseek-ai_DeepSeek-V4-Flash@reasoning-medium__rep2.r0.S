.globl trmm
.type trmm, @function
trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm0, %ymm15    # ymm15 = alpha broadcast

    xorl %r8d, %r8d               # i = 0
.Louter:
    cmpq %rdi, %r8                # i >= m ?
    jge .Ldone

    # r12 = B + i*n*8  (pointer to row i of B)
    movq %r8, %rax                # i
    imulq %rsi, %rax              # i*n
    leaq (%rcx,%rax,8), %r12

    # rbx = m - i - 1  (number of k iterations)
    movq %rdi, %rbx
    subq %r8, %rbx
    decq %rbx
    jle .Lno_inner                # if <=0, no k loop

    # r14 = A + ((i+1)*m + i)*8   (first A element for k = i+1)
    movq %r8, %rax
    imulq %rdi, %rax              # i*m
    addq %rdi, %rax               # (i+1)*m
    addq %r8, %rax                # (i+1)*m + i
    shlq $3, %rax
    leaq (%rdx,%rax), %r14

    # r13 = B + (i+1)*n*8         (row i+1 of B)
    movq %r8, %rax
    incq %rax                     # i+1
    imulq %rsi, %rax
    shlq $3, %rax
    leaq (%rcx,%rax), %r13

.Lkloop:
    # load a = A[k*m+i]
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm1     # ymm1 = a broadcast

    # setup j loop
    movq %r12, %r9                # r9 -> B_i row
    movq %r13, %r10               # r10 -> B_k row
    movq %rsi, %r11               # r11 = n (remaining)

    # vector loop: 4 doubles at a time
    cmpq $4, %r11
    jl .Lscalar_tail

.Lvec:
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r9), %ymm3
    vaddpd %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r9)
    addq $32, %r9
    addq $32, %r10
    subq $4, %r11
    cmpq $4, %r11
    jge .Lvec

    testq %r11, %r11
    jz .Lnext_k

.Lscalar_tail:
.Lscalar:
    vmovsd (%r10), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r9), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r9)
    addq $8, %r9
    addq $8, %r10
    decq %r11
    jne .Lscalar

.Lnext_k:
    # advance A pointer by m, B_k pointer by n
    leaq (%r14,%rdi,8), %r14
    leaq (%r13,%rsi,8), %r13
    decq %rbx
    jg .Lkloop

.Lno_inner:
    # multiply entire B_i row by alpha
    movq %r12, %r9                # r9 -> B_i row
    movq %rsi, %r11               # n

    cmpq $4, %r11
    jl .Lalpha_scalar

.Lalpha_vec:
    vmovupd (%r9), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    subq $4, %r11
    cmpq $4, %r11
    jge .Lalpha_vec

    testq %r11, %r11
    jz .Lnext_i

.Lalpha_scalar:
.Lalpha_scalar_loop:
    vmovsd (%r9), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    decq %r11
    jne .Lalpha_scalar_loop

.Lnext_i:
    incq %r8
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmm, .-trmm
