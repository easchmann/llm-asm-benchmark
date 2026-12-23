# jacobi2d: 2D Jacobi stencil update, tsteps iterations, alternating A->B->A.
#
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

.section .rodata
    .align 8
.LC0:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d,@function

# SWEEP SRC, DST : does one full interior-sweep pass, reading from SRC and
# writing into DST, for the whole n x n grid.
#
# Persistent (constant for the whole sweep / whole function) registers used:
#   r10 = n*8            (row stride in bytes)
#   r12 = (n-1)*rowbytes (byte offset of the last row)
#   rdi = (n-1)*8        (byte offset of the last column)
#   xmm5 = 0.2
#
# Scratch registers used inside the macro: rax, rcx, rdx, r8, r15, rsi,
# xmm0-xmm4.
.macro SWEEP SRC, DST
    movq \SRC, %rax          # pAboveRow = SRC + row(0)
    movq \SRC, %rcx
    addq %r10, %rcx           # pCurRow   = SRC + row(1)
    movq %rcx, %rdx
    addq %r10, %rdx           # pBelowRow = SRC + row(2)
    movq \DST, %r8
    addq %r10, %r8            # pDestRow  = DST + row(1)
    movq \SRC, %r15
    addq %r12, %r15           # rowEndPtr = SRC + row(n-1)  (exclusive bound)

.Lrowloop\@:
    cmpq %r15, %rcx
    jae .Lrowdone\@

    movq $8, %rsi              # column byte-offset, start at j = 1
.Lcolloop\@:
    movsd (%rax,%rsi,1), %xmm0   # above  = SRC[i-1][j]
    movsd (%rdx,%rsi,1), %xmm1   # below  = SRC[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%rcx,%rsi,1), %xmm2   # center = SRC[i][j]
    addsd %xmm2, %xmm0
    movsd -8(%rcx,%rsi,1), %xmm3 # left   = SRC[i][j-1]
    addsd %xmm3, %xmm0
    movsd 8(%rcx,%rsi,1), %xmm4  # right  = SRC[i][j+1]
    addsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0           # * 0.2
    movsd %xmm0, (%r8,%rsi,1)    # DST[i][j] = result

    addq $8, %rsi
    cmpq %rdi, %rsi
    jb .Lcolloop\@

    addq %r10, %rax
    addq %r10, %rcx
    addq %r10, %rdx
    addq %r10, %r8
    jmp .Lrowloop\@
.Lrowdone\@:
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %rbx           # rbx = tsteps (loop counter)
    movq %rsi, %r9            # r9  = n (temporary)
    movq %rdx, %r13           # r13 = A
    movq %rcx, %r14           # r14 = B

    movq %r9, %r10
    salq $3, %r10              # r10 = n*8  (row stride in bytes)

    movq %r10, %rdi
    subq $8, %rdi               # rdi = (n-1)*8  (last column byte offset)

    movq %r9, %r12
    subq $1, %r12
    imulq %r10, %r12            # r12 = (n-1)*rowbytes  (last row byte offset)

    movsd .LC0(%rip), %xmm5     # xmm5 = 0.2, kept constant for whole function

.Louter:
    testq %rbx, %rbx
    jz .Ldone

    SWEEP %r13, %r14            # B = jacobi(A)
    SWEEP %r14, %r13            # A = jacobi(B)

    decq %rbx
    jmp .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
