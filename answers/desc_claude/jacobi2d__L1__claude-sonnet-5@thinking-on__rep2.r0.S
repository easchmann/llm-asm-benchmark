# jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
# AT&T syntax, x86-64 SysV calling convention.

    .text

# PASS computes one Jacobi sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+
# src[i][j+1]+src[i+1][j]+src[i-1][j]) for interior points, using the
# following fixed registers:
#   %r8  = n
#   %r9  = tsteps counter (not touched here)
#   %r11 = n-1 (loop bound, both i and j must stay < n-1)
#   %r14 = row stride in bytes (n*8)
#   %xmm2 = 0.2 constant
# Scratch: %rax,%rbx,%rcx,%rdx,%rsi,%rdi,%r10,%r15,%xmm0,%xmm1
.macro PASS src, dst
    movq $1, %r10
.Lirow\@:
    cmpq %r11, %r10
    jge .Lirow_end\@

    movq %r10, %rax
    imulq %r14, %rax               # rax = i * stride (bytes)
    leaq (\src,%rax,1), %rbx       # rowi    = src + i*stride
    leaq (\dst,%rax,1), %rdx       # dstrow  = dst + i*stride
    movq %rbx, %rsi
    subq %r14, %rsi                # rowim1  = rowi - stride
    movq %rbx, %rdi
    addq %r14, %rdi                # rowip1  = rowi + stride

    movq $1, %r15
.Ljcol\@:
    cmpq %r11, %r15
    jge .Ljcol_end\@

    movq %r15, %rcx
    shlq $3, %rcx                  # rcx = j*8

    movsd (%rbx,%rcx,1), %xmm0     # center
    movsd -8(%rbx,%rcx,1), %xmm1   # left
    addsd %xmm1, %xmm0
    movsd 8(%rbx,%rcx,1), %xmm1    # right
    addsd %xmm1, %xmm0
    movsd (%rdi,%rcx,1), %xmm1     # down (i+1)
    addsd %xmm1, %xmm0
    movsd (%rsi,%rcx,1), %xmm1     # up (i-1)
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rdx,%rcx,1)

    incq %r15
    jmp .Ljcol\@
.Ljcol_end\@:

    incq %r10
    jmp .Lirow\@
.Lirow_end\@:
.endm

    .globl jacobi2d
    .type jacobi2d,@function
jacobi2d:
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx

    movq %rdi, %r9                 # tsteps
    movq %rsi, %r8                 # n
    movq %rdx, %r12                # A base
    movq %rcx, %r13                # B base

    movq %r8, %r14
    shlq $3, %r14                  # stride = n*8

    movq %r8, %r11
    decq %r11                      # n-1

    movq $0x3FC999999999999A, %rax
    movq %rax, %xmm2                # xmm2 = 0.2

    testq %r9, %r9
    jle .Lend

.Ltime_loop:
    PASS %r12, %r13                 # B = f(A)
    PASS %r13, %r12                 # A = f(B)
    decq %r9
    jnz .Ltime_loop

.Lend:
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size jacobi2d, .-jacobi2d
