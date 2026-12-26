.globl mvt
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx            # rbx = n
    movq %r9, %r12             # r12 = A base
    movq %rcx, %r13            # r13 = y_1 base (will be reused for y_2 later)
    movq %rsi, %r14            # r14 = x1 base (will be reused for x2 later)

    testq %rbx, %rbx
    jz .restore_and_return

    # ---------- FIRST LOOP:  x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq %rdi, %rdi            # i = 0
.outer1:
    cmpq %rbx, %rdi
    jge .end_outer1

    # compute i*n*8 -> used for offset in A
    movq %rdi, %rax
    imulq %rbx, %rax           # rax = i*n
    shlq $3, %rax              # rax = i*n*8

    vxorpd %ymm0, %ymm0, %ymm0 # acc for vector part
    xorq %rsi, %rsi            # j = 0

    # vector loop for j = 0,4,8,... while j+4 <= n
.vector_loop1:
    leaq 4(%rsi), %rcx
    cmpq %rcx, %rbx            # if j+4 > n, exit vector loop
    jl .scalar_tail1

    # load y_1[j..j+3]
    vmovupd (%r13,%rsi,8), %ymm1
    # load A[i*n + j .. +3]
    movq %rax, %rdx
    addq %rsi, %rdx
    vmovupd (%r12,%rdx,8), %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rsi
    jmp .vector_loop1

.scalar_tail1:
    cmpq %rbx, %rsi
    jge .end_inner1
    # scalar: load y_1[j], A[i*n+j], multiply, add to xmm0
    movsd (%r13,%rsi,8), %xmm1
    movq %rax, %rdx
    addq %rsi, %rdx
    movsd (%r12,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rsi
    jmp .scalar_tail1

.end_inner1:
    # reduce ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # now xmm0[0] = sum

    # add to x1[i] (note: i*8 for byte offset)
    movq %rdi, %rcx
    shlq $3, %rcx               # rcx = i*8
    movsd (%r14,%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rcx)

    incq %rdi
    jmp .outer1
.end_outer1:
    # ---------- SECOND LOOP:  x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    # reset pointers for second loop
    movq %r8, %r13             # r13 = y_2
    movq %rdx, %r14            # r14 = x2

    xorq %rdi, %rdi            # i = 0
.outer2:
    cmpq %rbx, %rdi
    jge .end_outer2

    xorpd %xmm0, %xmm0         # acc = 0.0
    xorq %rsi, %rsi            # j = 0
.inner2:
    cmpq %rbx, %rsi
    jge .end_inner2

    # A[j*n + i]
    movq %rsi, %rax
    imulq %rbx, %rax           # j*n
    addq %rdi, %rax            # + i
    movsd (%r12,%rax,8), %xmm1   # A[j*n+i]

    movsd (%r13,%rsi,8), %xmm2   # y_2[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rsi
    jmp .inner2
.end_inner2:
    # add to x2[i] (note: i*8 for byte offset)
    movq %rdi, %rcx
    shlq $3, %rcx               # rcx = i*8
    movsd (%r14,%rcx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rcx)

    incq %rdi
    jmp .outer2
.end_outer2:

.restore_and_return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
