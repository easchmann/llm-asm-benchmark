    .text
    .globl trmm
trmm:
    # System V: rdi=m, rsi=n, rdx=alpha (double), rcx=A, r8=B
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Convert alpha to ymm0 for reuse
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [alpha, alpha, alpha, alpha]

    # Loop i
    xorq %r9, %r9                  # i = 0
.Li_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # B row base = i * n
    movq %rsi, %rax               # rax = n
    imulq %r9, %rax               # rax = i*n
    leaq (%r8,%rax,8), %r10       # r10 = &B[i][0]

    # Loop j (we'll vectorize 4 at a time when possible)
    xorq %r11, %r11               # j = 0
.Lj_loop:
    cmpq %rsi, %r11
    jge .Lnext_i

    # Load old B[i][j .. j+3] (scalar or vector)
    # For simplicity use scalar version here (can be optimized but this is correct)
    movq %r11, %r12               # j
    movq %r11, %r13               # j

    # compute B[i][j] plus contributions
    leaq (%r10,%r11,8), %r14      # &B[i][j]
    movsd (%r14), %xmm1           # B[i][j]

    # Loop k
    leaq 1(%r9), %r15             # k_start = i+1
.Lk_loop:
    cmpq %rdi, %r15
    jge .Lapply_alpha

    # A[k][i] = A[k*m + i]
    movq %r15, %rax
    imulq %rdi, %rax              # k*m
    addq %r9, %rax                # + i
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm2           # A[k][i]

    # B[k][j]
    movq %r15, %rax
    imulq %rsi, %rax              # k*n
    addq %r11, %rax               # + j
    leaq (%r8,%rax,8), %rax
    movsd (%rax), %xmm3

    mulsd %xmm2, %xmm3            # A[k][i] * B[k][j]
    addsd %xmm3, %xmm1            # B[i][j] += product

    incq %r15
    jmp .Lk_loop

.Lapply_alpha:
    mulsd %xmm0, %xmm1            # alpha * B[i][j]
    movsd %xmm1, (%r14)           # store result

    incq %r11
    jmp .Lj_loop

.Lnext_i:
    incq %r9
    jmp .Li_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
