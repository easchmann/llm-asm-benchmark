# jacobi2d.S
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

.macro STENCIL_PASS SRC, DST
    movq $1, %r8                 # i = 1
.Li_loop\@:
    cmpq %r9, %r8                # compare i with (n-2)
    jg .Li_end\@                 # if i > n-2, done

    movq %r8, %rax
    imulq %r10, %rax             # rax = i * (n*8)  (row byte offset)

    leaq (\SRC, %rax), %rsi      # rsi = row i of SRC
    leaq (\DST, %rax), %rdi      # rdi = row i of DST

    movq %rsi, %rcx
    subq %r10, %rcx              # rcx = row (i-1) of SRC
    movq %rsi, %rdx
    addq %r10, %rdx              # rdx = row (i+1) of SRC

    movq $1, %r11                # j = 1
.Lj_loop\@:
    cmpq %r9, %r11                # compare j with (n-2)
    jg .Lj_end\@                 # if j > n-2, done

    movq %r11, %rax
    shlq $3, %rax                # rax = j*8 (byte offset)

    movsd (%rsi,%rax), %xmm0      # SRC[i][j]
    movsd -8(%rsi,%rax), %xmm1    # SRC[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rsi,%rax), %xmm1     # SRC[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%rdx,%rax), %xmm1      # SRC[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%rcx,%rax), %xmm1      # SRC[i-1][j]
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0           # *0.2

    movsd %xmm0, (%rdi,%rax)      # DST[i][j] = result

    incq %r11
    jmp .Lj_loop\@
.Lj_end\@:

    incq %r8
    jmp .Li_loop\@
.Li_end\@:
.endm

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r13
    push %r14
    push %r15

    movq %rdi, %r15          # r15 = tsteps
    movq %rsi, %r9
    subq $2, %r9              # r9 = n - 2
    movq %rsi, %r10
    shlq $3, %r10              # r10 = n * 8 (row stride in bytes)
    movq %rdx, %r13          # r13 = A
    movq %rcx, %r14          # r14 = B

    movsd .LC02(%rip), %xmm15 # xmm15 = 0.2 constant kept across loop

    xorq %rbx, %rbx          # t = 0
.Louter:
    cmp %r15, %rbx
    jge .Louter_end

    STENCIL_PASS %r13, %r14   # B = f(A)
    STENCIL_PASS %r14, %r13   # A = f(B)

    incq %rbx
    jmp .Louter
.Louter_end:

    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC02:
    .double 0.2
