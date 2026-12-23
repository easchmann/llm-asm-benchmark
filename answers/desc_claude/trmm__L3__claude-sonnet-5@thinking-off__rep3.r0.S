# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes  B := alpha * transpose(A) * B   in place.
#
# A is m x m, row-major (A[r*m + c] is element (r,c)), unit lower
# triangular: entries with r > c are the real sub-diagonal values,
# the diagonal is implicitly 1, entries with r < c are garbage and
# must be ignored.
#
# B is m x n, row-major (B[r*n + c] is element (r,c)). B is both the
# input and the output.
#
# For each output row i (0 <= i < m):
#   newB[i,:] = alpha * ( B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:] )
#
# Processing i ascending (0,1,...,m-1) is safe to do in place: the
# formula for row i only references rows k >= i of B. Rows with index
# > i have not yet been touched by the loop (the loop only overwrites
# row i' when its own iteration variable equals i'), so they still
# hold original data. Row i's own original value is consumed exactly
# once (the k = i term) before row i is overwritten, and no later
# iteration i' > i ever needs row i again (row i' only needs rows with
# index > i', and i < i' implies i is never in that range for i' > i).
#
# SysV AMD64 calling convention:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# This is a leaf function: no calls are made.

.globl trmm
.text
.p2align 4
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %rbp        # rbp = A base
    movq    %rcx, %r15        # r15 = B base

    vmovddup %xmm0, %xmm1               # xmm1 = {alpha, alpha}
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # ymm1 = {alpha x4}

    xorq    %r8, %r8          # r8 = i

.Lrow_loop:
    cmpq    %r10, %r8
    jge     .Ldone

    # r12 = &B[i,0]
    movq    %r8, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r12

    xorq    %rbx, %rbx        # rbx = j (column index)

.Lcol4_loop:
    movq    %r11, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lcol_tail_init

    vmovupd (%r12,%rbx,8), %ymm2     # acc = B[i, j:j+4]

    leaq    1(%r8), %r9              # k = i+1
.Lk4_loop:
    cmpq    %r10, %r9
    jge     .Lk4_done

    movq    %r9, %rax                # a = A[k*m + i]
    imulq   %r10, %rax
    addq    %r8, %rax
    vmovsd  (%rbp,%rax,8), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # ymm3 = broadcast(a)

    movq    %r9, %rax                # r13 = &B[k, j]
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r13
    vmovupd (%r13,%rbx,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2  # acc += a * B[k, j:j+4]

    incq    %r9
    jmp     .Lk4_loop

.Lk4_done:
    vmulpd  %ymm1, %ymm2, %ymm2      # acc *= alpha
    vmovupd %ymm2, (%r12,%rbx,8)     # B[i, j:j+4] = acc

    addq    $4, %rbx
    jmp     .Lcol4_loop

.Lcol_tail_init:
    cmpq    %r11, %rbx
    jge     .Lrow_next

.Lcol_tail:
    vmovsd  (%r12,%rbx,8), %xmm2     # acc = B[i,j]

    leaq    1(%r8), %r9
.Lk_tail_loop:
    cmpq    %r10, %r9
    jge     .Lk_tail_done

    movq    %r9, %rax
    imulq   %r10, %rax
    addq    %r8, %rax
    vmovsd  (%rbp,%rax,8), %xmm3     # a = A[k*m+i]

    movq    %r9, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax,8), %r13
    vmovsd  (%r13,%rbx,8), %xmm4
    vfmadd231sd %xmm3, %xmm4, %xmm2  # acc += a * B[k,j]

    incq    %r9
    jmp     .Lk_tail_loop

.Lk_tail_done:
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rbx,8)

    incq    %rbx
    cmpq    %r11, %rbx
    jl      .Lcol_tail
    jmp     .Lrow_next

.Lrow_next:
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
