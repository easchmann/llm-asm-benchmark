    .section .rodata
    .align 8
.Lconst_pt2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d,@function

# SWEEP SRC, DST
# Computes, for every interior row/col, DST[i][j] = 0.2*(SRC[i][j]+SRC[i][j-1]+SRC[i][j+1]+SRC[i-1][j]+SRC[i+1][j])
# Uses persistent regs: %r10 = stride (n*8 bytes), %r12 = CNT (n-2), %xmm15 = 0.2
# Scratch regs used: %rax, %rcx, %rdx, %rsi, %r9, %r11, %r13, %xmm0, %xmm1
    .macro SWEEP SRC, DST
    movq \SRC, %rax          # rax = base row pointer (row 0)
    addq %r10, %rax          # rax = pointer to row 1
    movq \DST, %rdx
    addq %r10, %rdx          # rdx = dst pointer to row 1
    movq %r12, %r13          # r13 = remaining row count
.Lrow\@:
    movq %rax, %rcx
    addq $8, %rcx             # rcx = pointer to col 1 of this row (src)
    movq %rdx, %rsi
    addq $8, %rsi             # rsi = pointer to col 1 of this row (dst)
    movq %r12, %r9            # r9 = remaining col count
.Lcol\@:
    movsd (%rcx), %xmm0        # center
    movsd -8(%rcx), %xmm1      # left
    addsd %xmm1, %xmm0
    movsd 8(%rcx), %xmm1       # right
    addsd %xmm1, %xmm0
    movq %rcx, %r11
    subq %r10, %r11
    movsd (%r11), %xmm1        # up
    addsd %xmm1, %xmm0
    movq %rcx, %r11
    addq %r10, %r11
    movsd (%r11), %xmm1        # down
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rcx
    addq $8, %rsi
    decq %r9
    jnz .Lcol\@
    addq %r10, %rax
    addq %r10, %rdx
    decq %r13
    jnz .Lrow\@
    .endm

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r15           # r15 = tsteps counter
    movq %rdx, %rbx           # rbx = A
    movq %rcx, %r14           # r14 = B

    leaq 0(,%rsi,8), %r10     # r10 = stride = n*8
    leaq -2(%rsi), %r12       # r12 = CNT = n-2

    movsd .Lconst_pt2(%rip), %xmm15

.Ltloop:
    SWEEP %rbx, %r14          # A -> B
    SWEEP %r14, %rbx          # B -> A
    decq %r15
    jnz .Ltloop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d
