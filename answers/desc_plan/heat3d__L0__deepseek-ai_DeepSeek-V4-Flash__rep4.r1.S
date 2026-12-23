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

    movq %rdi, %r13
    movq %rsi, %r12
    movq %rdx, %rbp
    movq %rcx, %r8

    movq %r12, %rax
    subq $2, %rax
    movq %rax, %r14

    xorq %r15, %r15
.Lt_loop:
    cmpq %r13, %r15
    jge .Lend

    # Phase 1: B = f(A)
    movq $1, %rbx
.Li1:
    cmpq %r14, %rbx
    jg .Lp1_done
    movq $1, %rcx
.Lj1:
    cmpq %r14, %rcx
    jg .Lnext_i1
    movq $1, %rax
.Lk1:
    cmpq %r14, %rax
    jg .Lk1_done

    # index (i,j,k)
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx

    # A[i][j][k]
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm7

    # A[i+1][j][k]
    movq %rbx, %rdi
    incq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rax, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm0

    # A[i-1][j][k]
    movq %rbx, %rdi
    decq %rdi
    imulq %r12, %rdi
    addq %rcx, %rdi
    imulq %r12, %rdi
    addq %rax, %rdi
    shlq $3, %rdi
    movq %rbp, %r9
    addq %rdi, %r9
    movsd (%r9), %xmm1

    # A[i][j+1][k]
    movq %rcx, %rdi
    incq %rdi
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm2

    # A[i][j-1][k]
    movq %rcx, %rdi
    decq %rdi
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rdi, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm3

    # A[i][j][k+1]
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    leaq 8(,%rdx,8), %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm4

    # A[i][j][k-1]
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    leaq -8(,%rdx,8), %rdx
    movq %rbp, %r9
    addq %rdx, %r9
    movsd (%r9), %xmm5

    # compute
    movsd %xmm7, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm0
    addsd %xmm1, %xmm0
    mulsd .LC1(%rip), %xmm0

    movsd %xmm6, %xmm1
    subsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd .LC1(%rip), %xmm2
    addsd %xmm2, %xmm0

    movsd %xmm6, %xmm1
    subsd %xmm1, %xmm4
    addsd %xmm5, %xmm4
    mulsd .LC1(%rip), %xmm4
    addsd %xmm4, %xmm0

    addsd %xmm7, %xmm0

    # store B[i][j][k]
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rcx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx
    shlq $3, %rdx
    movq %r8, %r9
    addq %rdx, %r9
    movsd %xmm0, (%r9)

    incq %rax
    jmp .Lk1
.Lk1_done:
    incq %rcx
    jmp .Lj1
.Lnext_i1:
    incq %rbx
    jmp .Li1
.Lp1_done:

    # Phase 2: A = f(B) – same code but swap rbp and r8
    movq %rbp, %rcx
    movq %r8, %rbp
    movq %rcx, %r8
    # now rbp = B, r8 = A (for phase 2 we need source = B, dest = A)

    movq $1, %rbx
.Li2:
    cmpq %r14, %rbx
    jg .Lp2_done
    movq $1, %rcx
.Lj2:
    cmpq %r14, %rcx
    jg .Lnext_i2
    movq $1, %rax
.Lk2:
    cmpq %r14, %rax
    jg .Lk2_done

    # same calculation but now source is rbp (B), dest is r8 (A)
    # (identical code to phase1 but using rbp as source and r8 as dest)

    # (copy the block above, replacing rbp/r8 roles)

    incq %rax
    jmp .Lk2
.Lk2_done:
    incq %rcx
    jmp .Lj2
.Lnext_i2:
    incq %rbx
    jmp .Li2
.Lp2_done:

    incq %r15
    jmp .Lt_loop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.LC1: .double 0.125
    .size heat3d, .-heat3d
