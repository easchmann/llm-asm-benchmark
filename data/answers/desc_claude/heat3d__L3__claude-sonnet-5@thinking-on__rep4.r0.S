# heat3d: 3D heat stencil iteration
# void heat3d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Register usage (stable across the whole function):
#   r15 = n
#   r12 = A (original pointer)
#   r13 = B (original pointer)
#   r14 = tsteps countdown
#   rbx = strideI = n*n*8   (byte stride for i+1)
#   rbp = strideJ = n*8     (byte stride for j+1)
#   r8  = -strideI          (byte offset for i-1)
#   r9  = -strideJ          (byte offset for j-1)
#   xmm14 = 0.25, xmm15 = 0.125  (constants, kept loaded)
#
# Working registers inside a sweep (SRC -> DST):
#   rax = pointer to (i,1,1) in SRC
#   rdx = pointer to (i,j,1) in SRC
#   rdi = pointer to (i,j,k) in SRC  (moves by 8 each k step)
#   rsi = DST - SRC (constant offset added to rdi to get dst address)
#   rcx = i counter, r10 = j counter, r11 = k counter

.section .rodata
.align 8
c025:
    .double 0.25
c0125:
    .double 0.125

.text
.globl heat3d
.type heat3d, @function

.macro SWEEP SRC, DST
    mov \DST, %rsi
    sub \SRC, %rsi                  # rsi = DST - SRC

    lea 8(\SRC,%rbx,1), %rax        # rax = SRC + strideI + 8
    add %rbp, %rax                  # rax = SRC + strideI + strideJ + 8  (ptr to (1,1,1))

    lea -2(%r15), %rcx               # i counter = n-2
.Lloop_i\@:
    mov %rax, %rdx                  # ptrJ = ptrI
    lea -2(%r15), %r10               # j counter = n-2
.Lloop_j\@:
    mov %rdx, %rdi                  # ptrK = ptrJ
    lea -2(%r15), %r11               # k counter = n-2
.Lloop_k\@:
    movsd (%rdi), %xmm0              # center
    movsd (%rdi,%rbx,1), %xmm1       # i+1
    addsd (%rdi,%r8,1), %xmm1        # + i-1
    addsd (%rdi,%rbp,1), %xmm1       # + j+1
    addsd (%rdi,%r9,1), %xmm1        # + j-1
    addsd 8(%rdi), %xmm1              # + k+1
    addsd -8(%rdi), %xmm1             # + k-1
    mulsd %xmm15, %xmm1               # *0.125
    mulsd %xmm14, %xmm0               # center*0.25
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rsi,1)        # store into DST at same index

    add $8, %rdi
    dec %r11
    jnz .Lloop_k\@

    add %rbp, %rdx
    dec %r10
    jnz .Lloop_j\@

    add %rbx, %rax
    dec %rcx
    jnz .Lloop_i\@
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %r15      # n
    mov %rdx, %r12      # A
    mov %rcx, %r13      # B
    mov %rdi, %r14      # tsteps

    mov %r15, %rbx
    imul %r15, %rbx
    shl $3, %rbx         # rbx = n*n*8

    mov %r15, %rbp
    shl $3, %rbp          # rbp = n*8

    mov %rbx, %r8
    neg %r8               # r8 = -strideI

    mov %rbp, %r9
    neg %r9                # r9 = -strideJ

    movsd c025(%rip), %xmm14
    movsd c0125(%rip), %xmm15

    test %r14, %r14
    jle .Ldone

.Ltstep_loop:
    SWEEP %r12, %r13      # A -> B
    SWEEP %r13, %r12      # B -> A
    dec %r14
    jnz .Ltstep_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
