    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    // Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq %rdi, %r14      // tsteps
    movq %rsi, %r15      // n
    movq %rdx, %r12      // A
    movq %rcx, %r13      // B

    // n - 2 (interior count)
    leaq -2(%r15), %r10

    // n^2
    movq %r15, %rax
    imulq %r15, %rax
    movq %rax, %rbx

    // Constant 0.125
    movsd .Lc125, %xmm7

    xorl %r11d, %r11d    // t = 0

.Ltloop:
    cmpq %r14, %r11
    jge .Ldone

    // Phase 1: B = 0.125*(sum of neighbors + 2*A)
    movq $1, %rsi         // i = 1
.Li1:
    cmpq %r10, %rsi
    jg .Lphase2

    // i * n^2
    movq %rsi, %rax
    imulq %rbx, %rax
    movq %rax, %r8        // r8 = i*n^2

    movq $1, %r9          // j = 1
.Lj1:
    cmpq %r10, %r9
    jg .Lnext_i1

    // base index = i*n^2 + j*n
    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    addq $1, %rax         // k = 1
    shlq $3, %rax         // * sizeof(double)
    // pointers to current A and B positions
    movq %r12, %rcx
    addq %rax, %rcx       // A_ptr
    movq %r13, %rdx
    addq %rax, %rdx       // B_ptr

    movq $1, %rdi         // k = 1
.Lk1:
    cmpq %r10, %rdi
    jg .Lnext_j1

    // load A center
    movsd (%rcx), %xmm0
    // A[i][j][k-1], A[i][j][k+1]
    movsd -8(%rcx), %xmm1
    movsd 8(%rcx), %xmm2

    // A[i][j-1][k] and A[i][j+1][k]
    movq %r15, %rax
    shlq $3, %rax         // n*8
    negq %rax
    movsd (%rcx,%rax), %xmm3
    negq %rax
    movsd (%rcx,%rax), %xmm4

    // A[i-1][j][k] and A[i+1][j][k]
    movq %rbx, %rax
    shlq $3, %rax         // n^2*8
    negq %rax
    movsd (%rcx,%rax), %xmm5
    negq %rax
    movsd (%rcx,%rax), %xmm6

    // sum = xmm1+xmm2+xmm3+xmm4+xmm5+xmm6
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    // add 2*A
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm1

    // * 0.125
    mulsd %xmm7, %xmm1
    movsd %xmm1, (%rdx)   // store to B

    // advance pointers by one double
    addq $8, %rcx
    addq $8, %rdx
    incq %rdi
    jmp .Lk1

.Lnext_j1:
    incq %r9
    jmp .Lj1

.Lnext_i1:
    incq %rsi
    jmp .Li1

.Lphase2:
    // Phase 2: A = 0.125*(sum of neighbors + 2*B)
    movq $1, %rsi         // i = 1
.Li2:
    cmpq %r10, %rsi
    jg .Lnext_t

    movq %rsi, %rax
    imulq %rbx, %rax
    movq %rax, %r8

    movq $1, %r9          // j = 1
.Lj2:
    cmpq %r10, %r9
    jg .Lnext_i2

    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    addq $1, %rax
    shlq $3, %rax
    movq %r12, %rcx
    addq %rax, %rcx       // A_ptr
    movq %r13, %rdx
    addq %rax, %rdx       // B_ptr

    movq $1, %rdi         // k = 1
.Lk2:
    cmpq %r10, %rdi
    jg .Lnext_j2

    // load B center
    movsd (%rdx), %xmm0
    movsd -8(%rdx), %xmm1
    movsd 8(%rdx), %xmm2

    movq %r15, %rax
    shlq $3, %rax
    negq %rax
    movsd (%rdx,%rax), %xmm3
    negq %rax
    movsd (%rdx,%rax), %xmm4

    movq %rbx, %rax
    shlq $3, %rax
    negq %rax
    movsd (%rdx,%rax), %xmm5
    negq %rax
    movsd (%rdx,%rax), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm1

    mulsd %xmm7, %xmm1
    movsd %xmm1, (%rcx)   // store to A

    addq $8, %rcx
    addq $8, %rdx
    incq %rdi
    jmp .Lk2

.Lnext_j2:
    incq %r9
    jmp .Lj2

.Lnext_i2:
    incq %rsi
    jmp .Li2

.Lnext_t:
    incq %r11
    jmp .Ltloop

.Ldone:
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lc125:
    .double 0.125
