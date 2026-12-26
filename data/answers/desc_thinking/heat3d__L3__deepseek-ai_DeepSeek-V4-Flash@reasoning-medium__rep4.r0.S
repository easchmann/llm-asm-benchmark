    .text
    .globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # save arguments
    movq %rdi, %r12   # tsteps
    movq %rsi, %rbx   # n
    movq %rdx, %r13   # A
    movq %rcx, %r14   # B

    # compute n_bytes = 8*n -> r15
    movq %rbx, %r15
    shlq $3, %r15

    # compute nn_bytes = 8*n*n -> rbp
    movq %rbx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    movq %rax, %rbp

    # n-2 -> rcx (interior count in each dimension)
    movq %rbx, %rcx
    subq $2, %rcx

    xorl %r8d, %r8d    # t = 0
.Ltloop:
    cmpq %r12, %r8
    jge .Ldone

    # ---------- Phase 1: B <- A ----------
    movq $1, %r9
.Liloop1:
    cmpq %rcx, %r9
    jg .Liloop1_end

    movq $1, %r10
.Ljloop1:
    cmpq %rcx, %r10
    jg .Ljloop1_end

    # index = (i*n + j)*n
    movq %r9, %rax
    imulq %rbx, %rax
    addq %r10, %rax
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %r11   # A_ij
    leaq (%r14,%rax,8), %rdi   # B_ij

    movq $1, %rsi              # k = 1
.Lkloop1:
    cmpq %rcx, %rsi
    jg .Lkloop1_end

    # load center and neighbours
    movsd (%r11,%rsi,8), %xmm0    # A[i,j,k]
    movsd -8(%r11,%rsi,8), %xmm1  # A[i,j,k-1]
    movsd 8(%r11,%rsi,8), %xmm2   # A[i,j,k+1]

    movq %r11, %rdx
    subq %rbp, %rdx
    movsd (%rdx,%rsi,8), %xmm3    # A[i-1,j,k]

    movq %r11, %rdx
    addq %rbp, %rdx
    movsd (%rdx,%rsi,8), %xmm4    # A[i+1,j,k]

    movq %r11, %rdx
    subq %r15, %rdx
    movsd (%rdx,%rsi,8), %xmm5    # A[i,j-1,k]

    movq %r11, %rdx
    addq %r15, %rdx
    movsd (%rdx,%rsi,8), %xmm6    # A[i,j+1,k]

    # sum = left + right + up + down + jminus + jplus
    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    # B = 0.25*A + 0.125*sum
    mulsd .LC25(%rip), %xmm0
    mulsd .LC125(%rip), %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rdi,%rsi,8)

    incq %rsi
    jmp .Lkloop1
.Lkloop1_end:

    incq %r10
    jmp .Ljloop1
.Ljloop1_end:

    incq %r9
    jmp .Liloop1
.Liloop1_end:

    # ---------- Phase 2: A <- B ----------
    movq $1, %r9
.Liloop2:
    cmpq %rcx, %r9
    jg .Liloop2_end

    movq $1, %r10
.Ljloop2:
    cmpq %rcx, %r10
    jg .Ljloop2_end

    # index = (i*n + j)*n
    movq %r9, %rax
    imulq %rbx, %rax
    addq %r10, %rax
    imulq %rbx, %rax
    leaq (%r14,%rax,8), %r11   # B_ij
    leaq (%r13,%rax,8), %rdi   # A_ij

    movq $1, %rsi
.Lkloop2:
    cmpq %rcx, %rsi
    jg .Lkloop2_end

    movsd (%r11,%rsi,8), %xmm0    # B[i,j,k]
    movsd -8(%r11,%rsi,8), %xmm1  # B[i,j,k-1]
    movsd 8(%r11,%rsi,8), %xmm2   # B[i,j,k+1]

    movq %r11, %rdx
    subq %rbp, %rdx
    movsd (%rdx,%rsi,8), %xmm3    # B[i-1,j,k]

    movq %r11, %rdx
    addq %rbp, %rdx
    movsd (%rdx,%rsi,8), %xmm4    # B[i+1,j,k]

    movq %r11, %rdx
    subq %r15, %rdx
    movsd (%rdx,%rsi,8), %xmm5    # B[i,j-1,k]

    movq %r11, %rdx
    addq %r15, %rdx
    movsd (%rdx,%rsi,8), %xmm6    # B[i,j+1,k]

    movsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm6, %xmm7

    mulsd .LC25(%rip), %xmm0
    mulsd .LC125(%rip), %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm7, (%rdi,%rsi,8)

    incq %rsi
    jmp .Lkloop2
.Lkloop2_end:

    incq %r10
    jmp .Ljloop2
.Ljloop2_end:

    incq %r9
    jmp .Liloop2
.Liloop2_end:

    incq %r8
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC25:
    .double 0.25
.LC125:
    .double 0.125
