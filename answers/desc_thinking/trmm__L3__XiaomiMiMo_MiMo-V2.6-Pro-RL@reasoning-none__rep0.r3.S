.globl trmm
.text

trmm:
    # SysV:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A (m x m, row-major)
    #   rcx = B (m x n, row-major)

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Spill alpha so we can broadcast it from memory into ymm15.
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm15

    # i = 0; r9 = &B[i][0]
    movq $0, %r8
    movq %rcx, %r9

    # r15 = byte stride of a row of A = m*8
    leaq (,%rdi,8), %r15

.Lloop_i:
    cmpq %rdi, %r8
    jge .Ldone

    # k starts at i+1
    leaq 1(%r8), %r10

    # r11 = &B[k][0] = B + (k*n)*8
    movq %r10, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r11

    # r12 = &A[k][i] = A + (k*m + i)*8
    movq %r10, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    leaq (%rdx,%rax,8), %r12

.Lloop_k:
    cmpq %rdi, %r10
    jge .Lscale_row

    # Broadcast A[k][i] into ymm1 (from memory, legal VEX.256 form)
    vbroadcastsd (%r12), %ymm1

    movq %r9, %r13            # &B[i][j]
    movq %r11, %r14           # &B[k][j]
    movq %rsi, %rbx           # j remaining

.Lloop_j:
    cmpq $4, %rbx
    jb .Ltail_j

    vmovupd (%r13), %ymm2
    vmovupd (%r14), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)

    addq $32, %r13
    addq $32, %r14
    subq $4, %rbx
    jmp .Lloop_j

.Ltail_j:
    testq %rbx, %rbx
    jz .Lnext_k

    vmovsd (%r13), %xmm2
    vmovsd (%r12), %xmm3
    vmulsd (%r14), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r13)

    addq $8, %r13
    addq $8, %r14
    decq %rbx
    jmp .Ltail_j

.Lnext_k:
    leaq (,%rsi,8), %rax
    addq %rax, %r11
    addq %r15, %r12
    incq %r10
    jmp .Lloop_k

.Lscale_row:
    movq %r9, %r13
    movq %rsi, %rbx

.Lscale4:
    cmpq $4, %rbx
    jb .Lscale1

    vmovupd (%r13), %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)

    addq $32, %r13
    subq $4, %rbx
    jmp .Lscale4

.Lscale1:
    testq %rbx, %rbx
    jz .Lnext_i

    vmovsd (%r13), %xmm2
    vmulsd (%rsp), %xmm2, %xmm2
    vmovsd %xmm2, (%r13)

    addq $8, %r13
    decq %rbx
    jmp .Lscale1

.Lnext_i:
    incq %r8
    leaq (,%rsi,8), %rax
    addq %rax, %r9
    jmp .Lloop_i

.Ldone:
    vzeroupper
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
