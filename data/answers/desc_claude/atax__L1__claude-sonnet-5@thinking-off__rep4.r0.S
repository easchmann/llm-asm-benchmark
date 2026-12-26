.text
.globl atax
.type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r10      # m
    movq %rsi, %r11      # n
    movq %rdx, %r12      # A
    movq %rcx, %r13      # x
    movq %r8,  %r14      # y
    movq %r9,  %r15      # tmp

    testq %r10, %r10
    jle .Ldone
    testq %r11, %r11
    jle .Ldone

    # zero y[0..n-1]
    xorq %rbx, %rbx
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_loop4:
    movq %r11, %rax
    subq %rbx, %rax
    cmpq $4, %rax
    jl .Lzero_tail
    vmovupd %ymm0, (%r14,%rbx,8)
    addq $4, %rbx
    jmp .Lzero_loop4
.Lzero_tail:
    cmpq %r11, %rbx
    jge .Lzero_done
    movq $0, (%r14,%rbx,8)
.Lzero_tail_loop:
    incq %rbx
    cmpq %r11, %rbx
    jl .Lzero_tail_store
    jmp .Lzero_done
.Lzero_tail_store:
    movq $0, (%r14,%rbx,8)
    jmp .Lzero_tail_loop
.Lzero_done:

    xorq %rbp, %rbp      # i = 0
.Lrow_loop:
    cmpq %r10, %rbp
    jge .Ldone

    # row pointer: A + i*n
    movq %rbp, %rax
    imulq %r11, %rax
    leaq (%r12,%rax,8), %rbx   # rbx = row ptr

    # compute tmp[i] = sum_j A[i][j]*x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rcx, %rcx              # j = 0

.Ldot_loop4:
    movq %r11, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Ldot_tail_prep
    vmovupd (%rbx,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq $4, %rcx
    jmp .Ldot_loop4

.Ldot_tail_prep:
    # horizontal sum of ymm1 into xmm1 scalar
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # xmm1 low = partial sum

.Ldot_tail_loop:
    cmpq %r11, %rcx
    jge .Ldot_done
    vmovsd (%rbx,%rcx,8), %xmm2
    vmovsd (%r13,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1
    incq %rcx
    jmp .Ldot_tail_loop

.Ldot_done:
    vmovsd %xmm1, (%r15,%rbp,8)   # tmp[i] = sum
    vmovddup %xmm1, %xmm5         # broadcast scalar to low128
    vinsertf128 $1, %xmm5, %ymm5, %ymm5  # broadcast to full ymm

    xorq %rcx, %rcx               # j = 0
.Laxpy_loop4:
    movq %r11, %rax
    subq %rcx, %rax
    cmpq $4, %rax
    jl .Laxpy_tail
    vmovupd (%rbx,%rcx,8), %ymm2      # A[i][j..j+3]
    vmovupd (%r14,%rcx,8), %ymm3      # y[j..j+3]
    vfmadd231pd %ymm2, %ymm5, %ymm3
    vmovupd %ymm3, (%r14,%rcx,8)
    addq $4, %rcx
    jmp .Laxpy_loop4

.Laxpy_tail:
    cmpq %r11, %rcx
    jge .Laxpy_done
    vmovsd (%rbx,%rcx,8), %xmm2
    vmovsd (%r14,%rcx,8), %xmm3
    vfmadd231sd %xmm2, %xmm5, %xmm3
    vmovsd %xmm3, (%r14,%rcx,8)
    incq %rcx
    jmp .Laxpy_tail

.Laxpy_done:
    incq %rbp
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size atax, .-atax
