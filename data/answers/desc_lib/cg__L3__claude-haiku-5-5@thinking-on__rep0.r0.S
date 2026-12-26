# cg.S - Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Scalar SSE2 code. No calls to other functions.
#
# work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N), N = nx*ny*nz.
#
# Register use:
#   r12 = nx, r13 = ny, r14 = nz, r15 = ny*nz, rbx = iterations left
#   stack locals: 0 N, 8 x, 16 r, 24 p, 32 q, 40 b, 48 rr

    .text

# MATVEC src, dst
# Computes dst = A * src for the grid in r12/r13/r14/r15.
# Clobbers rax, rbp, r10, r11, rcx, rdx, xmm0-xmm2.
.macro MATVEC s, d
    xor %ebp, %ebp
1:
    xor %r10d, %r10d
2:
    mov %rbp, %rax
    imul %r15, %rax
    mov %r10, %rdx
    imul %r14, %rdx
    add %rdx, %rax
    xor %r11d, %r11d
3:
    movsd (\s,%rax,8), %xmm1      # c
    movapd %xmm1, %xmm0
    addsd %xmm1, %xmm0            # 2c
    movapd %xmm0, %xmm2
    addsd %xmm0, %xmm2            # 4c
    addsd %xmm2, %xmm0            # 6c

    # k-1 neighbour (idx-1) if k > 0
    test %r11, %r11
    jz 4f
    subsd -8(\s,%rax,8), %xmm0
4:
    # k+1 neighbour (idx+1) if k < nz-1
    lea 1(%r11), %rcx
    cmp %r14, %rcx
    je 5f
    subsd 8(\s,%rax,8), %xmm0
5:
    # j-1 neighbour (idx-nz) if j > 0
    test %r10, %r10
    jz 6f
    mov %rax, %rcx
    sub %r14, %rcx
    subsd (\s,%rcx,8), %xmm0
6:
    # j+1 neighbour (idx+nz) if j < ny-1
    lea 1(%r10), %rcx
    cmp %r13, %rcx
    je 7f
    lea (%rax,%r14), %rcx
    subsd (\s,%rcx,8), %xmm0
7:
    # i-1 neighbour (idx-ny*nz) if i > 0
    test %rbp, %rbp
    jz 8f
    mov %rax, %rcx
    sub %r15, %rcx
    subsd (\s,%rcx,8), %xmm0
8:
    # i+1 neighbour (idx+ny*nz) if i < nx-1
    lea 1(%rbp), %rcx
    cmp %r12, %rcx
    je 9f
    lea (%rax,%r15), %rcx
    subsd (\s,%rcx,8), %xmm0
9:
    movsd %xmm0, (\d,%rax,8)
    inc %rax
    inc %r11
    cmp %r14, %r11
    jb 3b
    inc %r10
    cmp %r13, %r10
    jb 2b
    inc %rbp
    cmp %r12, %rbp
    jb 1b
.endm

    .globl cg
    .type cg, @function
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %rax            # work pointer (7th argument)
    sub $64, %rsp

    mov %rdi, %r12                # nx
    mov %rsi, %r13                # ny
    mov %rdx, %r14                # nz
    mov %rcx, %rbx                # iters
    mov %r8, 40(%rsp)             # b
    mov %r9, 8(%rsp)              # x

    mov %r13, %r15
    imul %r14, %r15               # ny*nz
    mov %r15, %rcx
    imul %r12, %rcx               # N = nx*ny*nz
    mov %rcx, (%rsp)

    mov %rax, 16(%rsp)            # r = work
    lea (%rax,%rcx,8), %rdx       # p = work + N
    mov %rdx, 24(%rsp)
    lea (%rdx,%rcx,8), %rdx       # q = work + 2N
    mov %rdx, 32(%rsp)

    # q = A x
    mov 8(%rsp), %rsi
    mov 32(%rsp), %rdi
    MATVEC %rsi, %rdi

    # r = b - q, p = r, rr = r.r
    mov 40(%rsp), %rsi
    mov 32(%rsp), %rdi
    mov 16(%rsp), %rdx
    mov 24(%rsp), %r8
    mov (%rsp), %rcx
    xor %eax, %eax
    xorpd %xmm3, %xmm3
.Linit:
    movsd (%rsi,%rax,8), %xmm0
    subsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdx,%rax,8)
    movsd %xmm0, (%r8,%rax,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    inc %rax
    cmp %rcx, %rax
    jb .Linit
    movsd %xmm3, 48(%rsp)

    test %rbx, %rbx
    jz .Ldone

.Liter:
    # q = A p
    mov 24(%rsp), %rsi
    mov 32(%rsp), %rdi
    MATVEC %rsi, %rdi

    # pq = p.q
    mov 24(%rsp), %rsi
    mov 32(%rsp), %rdi
    mov (%rsp), %rcx
    xor %eax, %eax
    xorpd %xmm4, %xmm4
.Lpq:
    movsd (%rsi,%rax,8), %xmm0
    mulsd (%rdi,%rax,8), %xmm0
    addsd %xmm0, %xmm4
    inc %rax
    cmp %rcx, %rax
    jb .Lpq

    # alpha = rr / pq
    movsd 48(%rsp), %xmm5
    divsd %xmm4, %xmm5

    # x += alpha p; r -= alpha q; rrn = r.r
    mov 8(%rsp), %r8              # x
    mov 24(%rsp), %rsi            # p
    mov 32(%rsp), %rdi            # q
    mov 16(%rsp), %rdx            # r
    mov (%rsp), %rcx
    xor %eax, %eax
    xorpd %xmm3, %xmm3
.Lupd:
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm5, %xmm0
    addsd (%r8,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)

    movsd (%rdi,%rax,8), %xmm1
    mulsd %xmm5, %xmm1
    movsd (%rdx,%rax,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%rax,8)

    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm3
    inc %rax
    cmp %rcx, %rax
    jb .Lupd

    # beta = rrn / rr_old
    movsd 48(%rsp), %xmm6
    movapd %xmm3, %xmm7
    divsd %xmm6, %xmm7

    # p = r + beta p
    mov 24(%rsp), %rsi            # p
    mov 16(%rsp), %rdi            # r
    mov (%rsp), %rcx
    xor %eax, %eax
.Lbeta:
    movsd (%rsi,%rax,8), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    cmp %rcx, %rax
    jb .Lbeta

    movsd %xmm3, 48(%rsp)         # rr = rrn

    dec %rbx
    jnz .Liter

.Ldone:
    movsd 48(%rsp), %xmm0
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
