    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha and beta
    vmovapd %xmm0, %xmm3        # alpha
    vmovapd %xmm1, %xmm4        # beta

    # r8 = m
    movq %rsi, %r8

    # rbx = i = 0
    xorl %ebx, %ebx

.Louter_i:
    cmpq %rbx, %rdi             # if i >= n, done
    jle .Ldone

    # Compute base of A row i: A + i*m*8
    movq %rcx, %r13             # r13 = A
    movq %rbx, %rax
    imulq %r8, %rax             # i*m
    shlq $3, %rax               # *8
    addq %rax, %r13             # r13 = A + i*m*8

    # r12 = j = 0
    xorl %r12d, %r12d

.Lmiddle_j:
    cmpq %rbx, %r12             # if j > i, done middle
    jg .Lnext_i

    # Compute base of A row j: A + j*m*8
    movq %rcx, %r14
    movq %r12, %rax
    imulq %r8, %rax             # j*m
    shlq $3, %rax
    addq %rax, %r14             # r14 = A + j*m*8

    # Compute address of C[i][j]: C + (i*n + j)*8
    movq %rdx, %r15
    movq %rbx, %rax
    imulq %rdi, %rax            # i*n
    addq %r12, %rax             # + j
    shlq $3, %rax
    addq %rax, %r15             # r15 = &C[i][j]

    # Initialize sum = 0
    vxorpd %xmm2, %xmm2, %xmm2   # scalar accumulator

    # r9 = k = 0
    xorl %r9d, %r9d

    # Vectorized loop: while k+4 <= m
    movq %r8, %rax
    andq $-4, %rax               # main count = m - (m%4)
    cmpq %r9, %rax
    jle .Ltail

    vxorpd %ymm7, %ymm7, %ymm7   # vector accumulator = 0

.Lvector_loop:
    cmpq %rax, %r9
    jge .Lvector_done

    # Load 4 doubles from A[i][k]
    vmovupd (%r13,%r9,8), %ymm5
    # Load 4 doubles from A[j][k]
    vmovupd (%r14,%r9,8), %ymm6

    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7

    addq $4, %r9
    jmp .Lvector_loop

.Lvector_done:
    # Horizontal reduce ymm7 -> xmm2
    vperm2f128 $1, %ymm7, %ymm7, %ymm5
    vaddpd %ymm5, %ymm7, %ymm7
    vhaddpd %ymm7, %ymm7, %ymm7
    vmovddup %xmm7, %xmm2       # copy low to high (already scalar in low)

.Ltail:
    cmpq %r8, %r9
    jge .Laccumulate

    # Scalar loop
.Lscalar_loop:
    vmovsd (%r13,%r9,8), %xmm5
    vmovsd (%r14,%r9,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    incq %r9
    cmpq %r8, %r9
    jl .Lscalar_loop

.Laccumulate:
    # Load C[i][j]
    vmovsd (%r15), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5   # beta*C
    vaddsd %xmm5, %xmm2, %xmm2   # beta*C + sum
    vmulsd %xmm3, %xmm2, %xmm2   # alpha*(beta*C+sum)   <- note: multiplication order does not matter, but we want beta*C + alpha*sum
    # Actually the formula is beta*C + alpha*sum. Fix:
    # Reload more carefully:
    vmovsd (%r15), %xmm5
    vmulsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm3, %xmm2, %xmm6   # alpha*sum (here xmm2 was sum)
    vaddsd %xmm5, %xmm6, %xmm2
    vmovsd %xmm2, (%r15)

    incq %r12
    jmp .Lmiddle_j

.Lnext_i:
    incq %rbx
    jmp .Louter_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
