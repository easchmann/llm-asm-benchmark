.globl mm2
.text

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original arguments that are in volatile registers before we clobber them
    movq %rcx, %r15          # save nl in callee-saved register

    # Load stack arguments
    movq 64(%rsp), %r10      # B
    movq 72(%rsp), %r11      # C
    movq 80(%rsp), %r12      # D

    # Phase 1: tmp = alpha*A*B
    movq %rdi, %rbx          # i
    movq %r8, %r13           # tmp row
    movq %r9, %r14           # A row

    movq %rsi, %rax
    andq $-4, %rax
    movq %rax, %r9           # vector width nj&~3

phase1_i_loop:
    cmpq %rdi, %rbx
    jge phase1_done

    # zero tmp row
    xorq %rbp, %rbp
    vxorpd %ymm4, %ymm4, %ymm4
    movq %r9, %rcx
    testq %rcx, %rcx
    jz 1f
0:  vmovupd %ymm4, (%r13,%rbp,8)
    addq $4, %rbp
    subq $4, %rcx
    jnz 0b
1:  cmpq %rsi, %rbp
    jge 3f
2:  movq $0, (%r13,%rbp,8)
    incq %rbp
    cmpq %rsi, %rbp
    jl 2b
3:

    # k loop
    xorq %rbp, %rbp          # k
    movq %r14, %rax          # keep A pointer
phase1_k_loop:
    cmpq %rdx, %rbp
    jge phase1_next_i

    vmovsd (%rax,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    # rowB = B + k*nj
    movq %r10, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    leaq (%r10,%rcx), %r8

    xorq %rax, %rax          # j index
    movq %r9, %rcx
    testq %rcx, %rcx
    jz 5f
4:  vmovupd (%r8,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r13,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jnz 4b
5:  cmpq %rsi, %rax
    jge 7f
6:  vmovsd (%r8,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%r13,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl 6b
7:
    incq %rbp
    jmp phase1_k_loop

phase1_next_i:
    movq %rsi, %rcx
    shlq $3, %rcx
    addq %rcx, %r13
    movq %rdx, %rcx
    shlq $3, %rcx
    addq %rcx, %r14
    incq %rbx
    jmp phase1_i_loop

phase1_done:

    # Phase 2: D = beta*D + tmp*C
    movq %rdi, %rbx          # i
    movq %r8, %r13           # tmp row
    movq %r12, %r14          # D row

    movq %r15, %rax
    andq $-4, %rax
    movq %rax, %r9           # vector width nl&~3

phase2_i_loop:
    cmpq %rdi, %rbx
    jge done

    # scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorq %rbp, %rbp
    movq %r9, %rcx
    testq %rcx, %rcx
    jz 9f
8:  vmovupd (%r14,%rbp,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rbp,8)
    addq $4, %rbp
    subq $4, %rcx
    jnz 8b
9:  cmpq %r15, %rbp
    jge 11f
10: vmovsd (%r14,%rbp,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rbp,8)
    incq %rbp
    cmpq %r15, %rbp
    jl 10b
11:

    # j loop
    xorq %rbp, %rbp          # j
phase2_j_loop:
    cmpq %rsi, %rbp
    jge phase2_next_i

    movq (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # rowC = C + j*nl
    movq %r11, %rcx
    imulq %rbp, %rcx
    shlq $3, %rcx
    leaq (%r11,%rcx), %rcx

    xorq %rax, %rax
    movq %r9, %rdx
    testq %rdx, %rdx
    jz 13f
12: vmovupd (%rcx,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq $4, %rax
    subq $4, %rdx
    jnz 12b
13: cmpq %r15, %rax
    jge 15f
14: vmovsd (%rcx,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmovsd (%r14,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r14,%rax,8)
    incq %rax
    cmpq %r15, %rax
    jl 14b
15:
    incq %rbp
    jmp phase2_j_loop

phase2_next_i:
    movq %rsi, %rcx
    shlq $3, %rcx
    addq %rcx, %r13

    movq %r15, %rcx
    shlq $3, %rcx
    addq %rcx, %r14

    incq %rbx
    jmp phase2_i_loop

done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
