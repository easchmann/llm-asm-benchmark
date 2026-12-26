# jacobi2d.S
# void jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 SysV ABI.

.section .rodata
    .align 8
.Lc02:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d,@function

# Performs one Jacobi sweep reading from SRC and writing into DST.
# Uses: rbx, rbp, r12 (read-only persistent), r8,r9,r10,r11,rax,rcx,rdx,rsi,rdi (scratch)
.macro JACOBI_PASS SRC, DST
    # limitI = SRC + (n-1)*stride  -> address of row (n-1)'s "cur" slot (exclusive bound)
    mov %rbp, %rbx
    imul %r12, %rbx
    add \SRC, %rbx

    lea (\SRC,%r12,1), %r9      # rowCur  = SRC + stride   (row i=1)
    mov \SRC, %r8               # rowPrev = SRC             (row i-1 = row 0)
    lea (%r9,%r12,1), %r10      # rowNext = rowCur + stride (row i+1 = row 2)
    lea (\DST,%r12,1), %r11     # rowDst  = DST + stride    (row i=1)

.Lpi_\@:
    cmp %rbx, %r9
    jge .Lpi_done_\@

    lea (%r9,%rbp,8), %rdi      # limitJ = rowCur + (n-1)*8

    lea 8(%r8), %rax            # pPrev = rowPrev + 8 (j=1)
    lea 8(%r9), %rcx            # pCur  = rowCur  + 8
    lea 8(%r10), %rdx           # pNext = rowNext + 8
    lea 8(%r11), %rsi           # pDst  = rowDst  + 8

.Lpj_\@:
    cmp %rdi, %rcx
    jge .Lpj_done_\@

    movsd (%rcx), %xmm0         # center
    movsd -8(%rcx), %xmm2       # left
    addsd %xmm2, %xmm0
    movsd 8(%rcx), %xmm2        # right
    addsd %xmm2, %xmm0
    movsd (%rdx), %xmm2         # down (i+1)
    addsd %xmm2, %xmm0
    movsd (%rax), %xmm2         # up (i-1)
    addsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0          # * 0.2
    movsd %xmm0, (%rsi)         # store to dst

    add $8, %rax
    add $8, %rcx
    add $8, %rdx
    add $8, %rsi
    jmp .Lpj_\@
.Lpj_done_\@:

    add %r12, %r8
    add %r12, %r9
    add %r12, %r10
    add %r12, %r11
    jmp .Lpi_\@
.Lpi_done_\@:
.endm

jacobi2d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # r15 = tsteps
    mov %rsi, %rbp          # rbp = n
    lea -1(%rbp), %rbp      # rbp = n-1
    lea (,%rsi,8), %r12     # r12 = n*8 (stride in bytes)
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B

    movsd .Lc02(%rip), %xmm1

    test %r15, %r15
    jle .Ldone

.Lt_loop:
    JACOBI_PASS %r13, %r14   # B = f(A)
    JACOBI_PASS %r14, %r13   # A = f(B)
    dec %r15
    jnz .Lt_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
