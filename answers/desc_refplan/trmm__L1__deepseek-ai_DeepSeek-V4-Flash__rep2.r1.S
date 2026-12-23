    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Broadcast alpha to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4   (vector count)
    movq    %rsi, %r12
    andq    $-4, %r12

    # r13 = n (used for scalar tail)
    movq    %rsi, %r13

    # r14 = m
    movq    %rdi, %r14

    # r15 = m * 8   (byte stride per row of A)
    leaq    (%rdi,%rdi,8), %r15   # r15 = 8*m ? no, 8*m is 8*rdi
    # Actually 8*m = rdi*8, so:
    leaq    (%rdi,%rdi,8), %r15   # rdi + rdi*8 = 9*rdi — that's wrong
    # Correct: use imulq
    imulq   $8, %rdi, %r15        # r15 = 8*m

    # rbx will hold i (row index)
    xorl    %ebx, %ebx            # i = 0

.Lrow_loop:
    cmpq    %r14, %rbx
    jge     .Ldone

    # r8 = &B[i][0] = B + 8*n*i
    movq    %rcx, %r8
    imulq   %r13, %rbx            # rbx = n*i   (note: rbx clobbered — we'll restore later)
    leaq    (%rcx,%rbx,8), %r8
    # restore i
    xorl    %ebx, %ebx            # we'll store i separately? 
    # Actually we lost i. Plan: keep i in r9 instead.

    # Replan: use r9 for i, keep it immutable.
    # But we already have r9 used. Let's pick new approach:
    # Keep i in r9 from start, never clobber it.

    # Since we already set r9 to 0 earlier? No we didn't.

    # Let's restart properly.

    # We'll keep i in rbx, but save original value.
    # Actually simplest: keep i in rbx and compute r8 using a temp register.

    # Rewrite from scratch:

    # i = 0 in rbx
    xorl    %ebx, %ebx
.Lrow_loop:
    cmpq    %r14, %rbx
    jge     .Ldone

    # r8 = B + 8*n*i
    movq    %rcx, %r8
    movq    %rbx, %rax
    imulq   %r13, %rax            # rax = n*i
    leaq    (%rcx,%rax,8), %r8

    # k = i+1
    movq    %rbx, %r11
    incq    %r11

.Lk_loop:
    cmpq    %r14, %r11
    jge     .Lscale_row

    # rax = &A[k][i] = A + 8*(k*m + i)
    movq    %r11, %rax
    imulq   %r14, %rax            # rax = k*m
    addq    %rbx, %rax            # + i
    leaq    (%rdx,%rax,8), %rax   # rax = &A[k][i]

    # r10 = &B[k][0] = B + 8*n*k
    movq    %r11, %r10
    imulq   %r13, %r10            # r10 = n*k
    leaq    (%rcx,%r10,8), %r10

    # broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # vector part
    xorl    %r9d, %r9d            # j = 0
.Lvec_loop:
    cmpq    %r12, %r9
    jge     .Lscalar_k

    vmovupd (%r8,%r9,8), %ymm3
    vmovupd (%r10,%r9,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r9,8)

    addq    $4, %r9
    jmp     .Lvec_loop

.Lscalar_k:
    # scalar remainder
.Lscalar_loop:
    cmpq    %r13, %r9
    jge     .Lk_next

    movsd   (%r8,%r9,8), %xmm3
    movsd   (%r10,%r9,8), %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r8,%r9,8)

    incq    %r9
    jmp     .Lscalar_loop

.Lk_next:
    incq    %r11
    jmp     .Lk_loop

.Lscale_row:
    # multiply row i by alpha
    xorl    %r9d, %r9d
.Lscale_vec:
    cmpq    %r12, %r9
    jge     .Lscale_scalar

    vmovupd (%r8,%r9,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r9,8)

    addq    $4, %r9
    jmp     .Lscale_vec

.Lscale_scalar:
    cmpq    %r13, %r9
    jge     .Lnext_row

    movsd   (%r8,%r9,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%r9,8)

    incq    %r9
    jmp     .Lscale_scalar

.Lnext_row:
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
