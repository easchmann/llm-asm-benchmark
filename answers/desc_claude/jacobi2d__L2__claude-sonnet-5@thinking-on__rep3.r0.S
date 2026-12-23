/* x86-64 AT&T-syntax implementation of:
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d,@function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %rbp          # rbp = tsteps (counter)
    movq %rsi, %r13          # r13 = n
    movq %rdx, %rbx          # rbx = A base pointer
    movq %rcx, %r15          # r15 = B base pointer

    leaq -2(%r13), %r14      # r14 = n-2  (= max interior index, and inner loop count)
    testq %r14, %r14
    jle  .Lend               # nothing to do if n-2 <= 0

    testq %rbp, %rbp
    jle  .Lend                # nothing to do if tsteps <= 0

    movsd .Lc02(%rip), %xmm0  # xmm0 = 0.2 (kept constant for whole function)

.Ltloop:
    # ============== Phase 1: B = f(A) ==============
    movq $1, %r8              # i = 1
.Lphase1_iloop:
    movq %r8, %rax
    imulq %r13, %rax          # rax = i*n
    leaq (%rbx,%rax,8), %r9   # r9 = A + i*n*8
    addq $8, %r9              # r9 = pC = &A[i*n+1]  (points at column j, starts j=1)

    movq %r13, %rdx
    shlq $3, %rdx              # rdx = n*8

    movq %r9, %r10
    subq %rdx, %r10            # r10 = pU = pC - n*8   (&A[i-1, j])
    movq %r9, %r11
    addq %rdx, %r11            # r11 = pD = pC + n*8   (&A[i+1, j])

    leaq (%r15,%rax,8), %r12   # r12 = B + i*n*8
    addq $8, %r12              # r12 = pOut = &B[i*n+1]

    movq %r14, %rcx            # loop count = n-2
.Lphase1_jloop:
    movsd -8(%r9), %xmm1        # A[i, j-1]
    movsd (%r9), %xmm2          # A[i, j]
    addsd %xmm2, %xmm1
    movsd 8(%r9), %xmm2         # A[i, j+1]
    addsd %xmm2, %xmm1
    movsd (%r10), %xmm2         # A[i-1, j]
    addsd %xmm2, %xmm1
    movsd (%r11), %xmm2         # A[i+1, j]
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r12)

    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jnz .Lphase1_jloop

    incq %r8
    cmpq %r14, %r8
    jle .Lphase1_iloop

    # ============== Phase 2: A = f(B) ==============
    movq $1, %r8               # i = 1
.Lphase2_iloop:
    movq %r8, %rax
    imulq %r13, %rax           # rax = i*n
    leaq (%r15,%rax,8), %r9    # r9 = B + i*n*8
    addq $8, %r9               # r9 = pC = &B[i*n+1]

    movq %r13, %rdx
    shlq $3, %rdx               # rdx = n*8

    movq %r9, %r10
    subq %rdx, %r10             # r10 = pU = &B[i-1, j]
    movq %r9, %r11
    addq %rdx, %r11             # r11 = pD = &B[i+1, j]

    leaq (%rbx,%rax,8), %r12    # r12 = A + i*n*8
    addq $8, %r12               # r12 = pOut = &A[i*n+1]

    movq %r14, %rcx
.Lphase2_jloop:
    movsd -8(%r9), %xmm1         # B[i, j-1]
    movsd (%r9), %xmm2           # B[i, j]
    addsd %xmm2, %xmm1
    movsd 8(%r9), %xmm2          # B[i, j+1]
    addsd %xmm2, %xmm1
    movsd (%r10), %xmm2          # B[i-1, j]
    addsd %xmm2, %xmm1
    movsd (%r11), %xmm2          # B[i+1, j]
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r12)

    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jnz .Lphase2_jloop

    incq %r8
    cmpq %r14, %r8
    jle .Lphase2_iloop

    decq %rbp
    jnz .Ltloop

.Lend:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d
