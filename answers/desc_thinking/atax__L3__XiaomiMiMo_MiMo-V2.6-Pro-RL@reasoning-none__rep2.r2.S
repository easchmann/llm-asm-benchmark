    .text
    .globl atax
    .type atax, @function
atax:
    # Args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12   # m
    movq %rsi, %r13   # n
    movq %rdx, %r14   # A
    movq %rcx, %r15   # x
    movq %r8, %rbx    # y
    movq %r9, %r10    # tmp (callee-saved? no, but we'll keep in register)

    # Phase 1: tmp[i] = dot(A row i, x)
    xorq %r8, %r8     # i = 0
.loop_rows:
    cmpq %r12, %r8
    jge .phase2

    # rsi = &A[i*n*8]
    movq %r8, %rax
    imulq %r13, %rax
    salq $3, %rax
    leaq (%r14, %rax), %rsi

    # Vector dot product over n elements
    xorpd %xmm0, %xmm0
    xorq %r9, %r9     # j = 0

    movq %r13, %r11
    andq $~3, %r11    # multiple of 4

.vec_loop:
    cmpq %r11, %r9
    jge .scalar_prep

    movupd (%rsi,%r9,8), %xmm1
    movupd (%r15,%r9,8), %xmm2
    mulpd %xmm1, %xmm2
    addpd %xmm2, %xmm0

    addq $4, %r9
    jmp .vec_loop

.scalar_prep:
    haddpd %xmm0, %xmm0    # now xmm0[0] = sum of all 4
    
.scalar_loop:
    cmpq %r13, %r9
    jge .store_tmp

    movsd (%rsi,%r9,8), %xmm1
    movsd (%r15,%r9,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp .scalar_loop

.store_tmp:
    movsd %xmm0, (%r10, %r8, 8)
    incq %r8
    jmp .loop_rows

    # Phase 2: y = A^T * tmp
.phase2:
    # Zero y
    xorq %r8, %r8
    xorpd %xmm0, %xmm0
.zero_y:
    cmpq %r13, %r8
    jge .calc_y
    movsd %xmm0, (%rbx,%r8,8)
    incq %r8
    jmp .zero_y

.calc_y:
    xorq %r8, %r8     # i = 0
.outer_y:
    cmpq %r12, %r8
    jge .done

    movsd (%r10,%r8,8), %xmm2   # tmp[i]

    # rsi = &A[i*n*8]
    movq %r8, %rax
    imulq %r13, %rax
    salq $3, %rax
    leaq (%r14, %rax), %rsi

    # y[j] += A[i,j] * tmp[i]
    xorq %r9, %r9
    movq %r13, %r11
    andq $~3, %r11

    unpcklpd %xmm2, %xmm2   # broadcast tmp[i] to both lanes

.vy_loop:
    cmpq %r11, %r9
    jge .s_prep

    movupd (%rbx,%r9,8), %xmm1
    movupd (%rsi,%r9,8), %xmm3
    mulpd %xmm2, %xmm3
    addpd %xmm3, %xmm1
    movupd %xmm1, (%rbx,%r9,8)

    addq $4, %r9
    jmp .vy_loop

.s_prep:
    unpcklpd %xmm2, %xmm2   # still broadcast (safe)

.sy_loop:
    cmpq %r13, %r9
    jge .next_row

    movsd (%rbx,%r9,8), %xmm1
    movsd (%rsi,%r9,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, (%rbx,%r9,8)

    incq %r9
    jmp .sy_loop

.next_row:
    incq %r8
    jmp .outer_y

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
