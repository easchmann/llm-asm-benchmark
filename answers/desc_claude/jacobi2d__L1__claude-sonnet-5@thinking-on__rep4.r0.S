/* x86-64 AT&T syntax, SysV ABI, GNU assembler
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 */

    .section .rodata
    .align 8
.Lconst_pt2:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d,@function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r9      # r9  = tsteps (loop counter)
    movq    %rsi, %r8      # r8  = n
    movq    %rdx, %r10     # r10 = A
    movq    %rcx, %r11     # r11 = B

    movsd   .Lconst_pt2(%rip), %xmm0   # xmm0 = 0.2 (kept constant)

    testq   %r9, %r9
    jle     .Ldone

.Ltstep_loop:
    /* ---------------- sweep: B <- f(A) ---------------- */
    movq    %r10, %rsi     # src = A
    movq    %r11, %rdi     # dst = B

    movq    $1, %r12       # i = 1
    movq    %r8, %r13
    subq    $2, %r13       # r13 = n-2 (max i, also max j)
    cmpq    %r13, %r12
    jg      2f
1:
    movq    %r12, %rax
    imulq   %r8, %rax           # rax = i*n
    leaq    (%rsi,%rax,8), %r14 # r14 = rowC = src + i*n*8
    leaq    (%rdi,%rax,8), %rdx # rdx = dstRow = dst + i*n*8

    movq    %r8, %rax
    shlq    $3, %rax            # rax = n*8
    movq    %r14, %r15
    subq    %rax, %r15          # r15 = rowU = rowC - n*8
    movq    %r14, %rbx
    addq    %rax, %rbx          # rbx = rowD = rowC + n*8

    movq    $1, %rcx            # j = 1
    cmpq    %r13, %rcx
    jg      4f
3:
    movsd   (%r14,%rcx,8), %xmm1      # rowC[j]
    movsd   -8(%r14,%rcx,8), %xmm2    # rowC[j-1]
    addsd   %xmm2, %xmm1
    movsd   8(%r14,%rcx,8), %xmm2     # rowC[j+1]
    addsd   %xmm2, %xmm1
    movsd   (%rbx,%rcx,8), %xmm2      # rowD[j]
    addsd   %xmm2, %xmm1
    movsd   (%r15,%rcx,8), %xmm2      # rowU[j]
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)      # dstRow[j] = result

    incq    %rcx
    cmpq    %r13, %rcx
    jle     3b
4:
    incq    %r12
    cmpq    %r13, %r12
    jle     1b
2:

    /* ---------------- sweep: A <- f(B) ---------------- */
    movq    %r11, %rsi     # src = B
    movq    %r10, %rdi     # dst = A

    movq    $1, %r12       # i = 1
    movq    %r8, %r13
    subq    $2, %r13       # r13 = n-2
    cmpq    %r13, %r12
    jg      6f
5:
    movq    %r12, %rax
    imulq   %r8, %rax           # rax = i*n
    leaq    (%rsi,%rax,8), %r14 # r14 = rowC = src + i*n*8
    leaq    (%rdi,%rax,8), %rdx # rdx = dstRow = dst + i*n*8

    movq    %r8, %rax
    shlq    $3, %rax            # rax = n*8
    movq    %r14, %r15
    subq    %rax, %r15          # r15 = rowU = rowC - n*8
    movq    %r14, %rbx
    addq    %rax, %rbx          # rbx = rowD = rowC + n*8

    movq    $1, %rcx            # j = 1
    cmpq    %r13, %rcx
    jg      8f
7:
    movsd   (%r14,%rcx,8), %xmm1      # rowC[j]
    movsd   -8(%r14,%rcx,8), %xmm2    # rowC[j-1]
    addsd   %xmm2, %xmm1
    movsd   8(%r14,%rcx,8), %xmm2     # rowC[j+1]
    addsd   %xmm2, %xmm1
    movsd   (%rbx,%rcx,8), %xmm2      # rowD[j]
    addsd   %xmm2, %xmm1
    movsd   (%r15,%rcx,8), %xmm2      # rowU[j]
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)      # dstRow[j] = result

    incq    %rcx
    cmpq    %r13, %rcx
    jle     7b
8:
    incq    %r12
    cmpq    %r13, %r12
    jle     5b
6:

    decq    %r9
    jnz     .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
