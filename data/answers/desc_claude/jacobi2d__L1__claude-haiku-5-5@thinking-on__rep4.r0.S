# jacobi2d: 2D Jacobi stencil, x86-64 SysV, GNU as (AT&T syntax)
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Each sweep reads one array and writes the other. The loop runs 2*tsteps
# sweeps, swapping source and destination after each one (A->B, B->A, ...).
# Interior points are processed two at a time with SSE2 packed doubles,
# with a scalar tail for odd-length rows. The summation order matches the
# reference formula, so results are bit-identical to a straightforward
# scalar implementation.
#
# Register map:
#   r8  = row stride in bytes (n*8)
#   r9  = current source base
#   r10 = current destination base
#   r11 = remaining sweeps (2*tsteps)
#   r12 = byte offset of last interior column ((n-2)*8)
#   rdi = n-1 (row loop bound)
#   r13 = row index i
#   r14 = source row base (element (i,0))
#   r15 = destination row base (element (i,0))
#   rbx = byte offset of current column j
#   rax = source row i+1 base, rdx = source row i-1 base
#   xmm15 = {0.2, 0.2}

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Ldone

    movq %rsi, %r8
    shlq $3, %r8                # r8 = n*8
    leaq -2(%rsi), %r12
    shlq $3, %r12               # r12 = (n-2)*8
    leaq (%rdi,%rdi), %r11      # r11 = 2*tsteps
    leaq -1(%rsi), %rdi         # rdi = n-1
    movq %rdx, %r9              # src = A
    movq %rcx, %r10             # dst = B
    movsd .LC0(%rip), %xmm15
    unpcklpd %xmm15, %xmm15     # broadcast 0.2

.Liter:
    movq $1, %r13
.Lrow:
    cmpq %rdi, %r13             # i < n-1 ?
    jge .Lrow_end

    movq %r13, %rax
    imulq %r8, %rax             # rax = i*stride
    leaq (%r9,%rax), %r14       # src row i
    leaq (%r10,%rax), %r15      # dst row i

    movq %r14, %rax
    addq %r8, %rax              # src row i+1
    movq %r14, %rdx
    subq %r8, %rdx              # src row i-1

    movq $8, %rbx               # j = 1
.Lpair:
    cmpq %r12, %rbx             # need j+1 <= n-2
    jge .Lpair_end

    movupd (%r14,%rbx), %xmm0       # A[i][j],   A[i][j+1]
    movupd -8(%r14,%rbx), %xmm1     # A[i][j-1], A[i][j]
    movupd 8(%r14,%rbx), %xmm2      # A[i][j+1], A[i][j+2]
    addpd %xmm1, %xmm0              # c + l
    addpd %xmm2, %xmm0              # + r
    movupd (%rax,%rbx), %xmm3       # A[i+1][j..]
    addpd %xmm3, %xmm0              # + d
    movupd (%rdx,%rbx), %xmm3       # A[i-1][j..]
    addpd %xmm3, %xmm0              # + u
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%r15,%rbx)

    addq $16, %rbx
    jmp .Lpair
.Lpair_end:
    cmpq %r12, %rbx             # one interior column left?
    jne .Lnext

    movsd (%r14,%rbx), %xmm0
    movsd -8(%r14,%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%r14,%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rax,%rbx), %xmm1
    addsd %xmm1, %xmm0
    movsd (%rdx,%rbx), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r15,%rbx)

.Lnext:
    incq %r13
    jmp .Lrow
.Lrow_end:
    xchgq %r9, %r10             # swap src/dst for next sweep
    decq %r11
    jnz .Liter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
