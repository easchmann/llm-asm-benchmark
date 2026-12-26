.section .rodata
.align 8
.LC0:
    .double 0.125
.LC1:
    .double 0.25

.text
.globl heat3d
.type heat3d, @function

.macro HEAT_UPDATE src, dst
    movq $1, %r8                # i = 1
.Li_\@:
    movq %r13, %rax
    subq $2, %rax               # n-2
    cmpq %rax, %r8
    jg .Lend_i_\@

    # j = 1
    movq $1, %rcx
.Lj_\@:
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rcx
    jg .Lend_j_\@

    # compute offset = i*n^2 + j*n
    movq %r8, %rax
    imulq %rbx, %rax            # i*n^2
    movq %rcx, %r9
    imulq %r13, %r9             # j*n
    addq %r9, %rax              # element offset

    # base pointers for this (i,j)
    leaq 0(\src, %rax, 8), %rdx # src + offset*8
    leaq 0(\dst, %rax, 8), %rsi # dst + offset*8

    # k = 1
    movq $1, %rdi
.Lk_\@:
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %rdi
    jg .Lend_k_\@

    # current element address
    leaq (%rdx,%rdi,8), %rax    # cur = src + k*8

    # load neighbors
    # above: cur - n^2*8
    movq %rax, %r9
    subq %r11, %r9
    movsd (%r9), %xmm1

    # below: cur + n^2*8
    movq %rax, %r10
    addq %r11, %r10
    movsd (%r10), %xmm2

    # left: cur - n*8
    movq %rax, %r9
    subq %rbp, %r9
    movsd (%r9), %xmm3

    # right: cur + n*8
    movq %rax, %r10
    addq %rbp, %r10
    movsd (%r10), %xmm4

    # k-1, k+1
    movsd -8(%rax), %xmm5
    movsd  8(%rax), %xmm6

    # center
    movsd (%rax), %xmm0

    # sum = a(i-1) + a(i+1) + a(j-1) + a(j+1) + a(k-1) + a(k+1)
    addsd %xmm1, %xmm2
    addsd %xmm2, %xmm3
    addsd %xmm3, %xmm4
    addsd %xmm4, %xmm5
    addsd %xmm5, %xmm6

    # result = 0.25 * center + 0.125 * sum
    mulsd %xmm9, %xmm0   # 0.25 * center
    mulsd %xmm8, %xmm6   # 0.125 * sum
    addsd %xmm6, %xmm0

    # store to dst
    movsd %xmm0, (%rsi,%rdi,8)

    incq %rdi
    jmp .Lk_\@
.Lend_k_\@:
    incq %rcx
    jmp .Lj_\@
.Lend_j_\@:
    incq %r8
    jmp .Li_\@
.Lend_i_\@:
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # n^2
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx

    # byte offsets: n*8 in rbp, n^2*8 in r11
    movq %r13, %rbp
    shlq $3, %rbp          # n*8
    movq %rbx, %r11
    shlq $3, %r11          # n^2*8

    # constants
    movsd .LC0(%rip), %xmm8
    movsd .LC1(%rip), %xmm9

.Ltsteps_loop:
    # Phase 1: B[i][j][k] = f(A)
    HEAT_UPDATE %r14, %r15

    # Phase 2: A[i][j][k] = f(B)
    HEAT_UPDATE %r15, %r14

    decq %r12
    jnz .Ltsteps_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size heat3d, .-heat3d
