# void-free CG solver for the 3D 7-point Laplacian (x86-64, SysV, GNU as, AT&T)
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout: r = work[0..N), p = work[N..2N), q = work[2N..3N), N = nx*ny*nz
#
# Stack locals (relative to %rsp after prologue):
#   0 nx, 8 ny, 16 nz, 24 N, 32 iters, 40 b, 48 x,
#   56 r, 64 p, 72 q, 80 rr, 88 unused, 96 unused

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .text
    .globl cg
    .type cg, @function

# MATVEC: q = A * S, where S is in %r12 and q is in %r13.
# Clobbers rax, rbx, rdx, rbp, r9, r10, r11, r14, r15.
.macro MATVEC
    mov 0(%rsp), %rbx          # nx
    mov 8(%rsp), %r15          # ny
    mov 16(%rsp), %r14         # nz
    mov %r15, %rbp
    imul %r14, %rbp            # sx = ny*nz
    xor %r9, %r9               # i = 0
1:  xor %r10, %r10             # j = 0
2:  xor %r11, %r11             # k = 0
    mov %r9, %rax
    imul %rbp, %rax            # i*sx
    mov %r10, %rdx
    imul %r14, %rdx            # j*nz
    add %rdx, %rax             # idx base = (i*ny+j)*nz
3:  movsd (%r12,%rax,8), %xmm0
    mulsd .LC6(%rip), %xmm0    # 6*center
    # k > 0 : neighbour idx-1
    test %r11, %r11
    jz 4f
    movsd -8(%r12,%rax,8), %xmm1
    subsd %xmm1, %xmm0
4:  # k < nz-1 : neighbour idx+1
    lea -1(%r14), %rdx
    cmp %rdx, %r11
    jge 5f
    movsd 8(%r12,%rax,8), %xmm1
    subsd %xmm1, %xmm0
5:  # j > 0 : neighbour idx-nz
    test %r10, %r10
    jz 6f
    mov %rax, %rdx
    sub %r14, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
6:  # j < ny-1 : neighbour idx+nz
    lea -1(%r15), %rdx
    cmp %rdx, %r10
    jge 7f
    mov %rax, %rdx
    add %r14, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
7:  # i > 0 : neighbour idx-sx
    test %r9, %r9
    jz 8f
    mov %rax, %rdx
    sub %rbp, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
8:  # i < nx-1 : neighbour idx+sx
    lea -1(%rbx), %rdx
    cmp %rdx, %r9
    jge 9f
    mov %rax, %rdx
    add %rbp, %rdx
    movsd (%r12,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
9:  movsd %xmm0, (%r13,%rax,8)
    inc %rax
    inc %r11
    cmp %r14, %r11
    jb 3b
    inc %r10
    cmp %r15, %r10
    jb 2b
    inc %r9
    cmp %rbx, %r9
    jb 1b
.endm

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $104, %rsp

    # save arguments
    mov %rdi, 0(%rsp)          # nx
    mov %rsi, 8(%rsp)          # ny
    mov %rdx, 16(%rsp)         # nz
    mov %rcx, 32(%rsp)         # iters
    mov %r8, 40(%rsp)          # b
    mov %r9, 48(%rsp)          # x

    # N = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, 24(%rsp)

    # r = work, p = work + N, q = work + 2N (in doubles)
    mov 160(%rsp), %rax        # work (7th argument)
    mov %rax, 56(%rsp)
    mov 24(%rsp), %rdx
    shl $3, %rdx               # N*8 bytes
    lea (%rax,%rdx), %rcx
    mov %rcx, 64(%rsp)         # p
    lea (%rcx,%rdx), %rcx
    mov %rcx, 72(%rsp)         # q

    # q = A x
    mov 48(%rsp), %r12
    mov 72(%rsp), %r13
    MATVEC

    # r = b - q ; p = r ; rr = r.r
    mov 40(%rsp), %rsi         # b
    mov 72(%rsp), %rdi         # q
    mov 56(%rsp), %r8          # r
    mov 64(%rsp), %r9          # p
    mov 24(%rsp), %rdx         # N
    xorpd %xmm2, %xmm2
    xor %rcx, %rcx
.Linit:
    movsd (%rsi,%rcx,8), %xmm0
    subsd (%rdi,%rcx,8), %xmm0
    movsd %xmm0, (%r8,%rcx,8)
    movsd %xmm0, (%r9,%rcx,8)
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    inc %rcx
    cmp %rdx, %rcx
    jb .Linit
    movsd %xmm2, 80(%rsp)      # rr

    mov 32(%rsp), %rax         # iters
    test %rax, %rax
    jz .Ldone

.Liter:
    # q = A p
    mov 64(%rsp), %r12
    mov 72(%rsp), %r13
    MATVEC

    # pq = p.q
    mov 64(%rsp), %rsi
    mov 72(%rsp), %rdi
    mov 24(%rsp), %rdx
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.Lpq:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdi,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdx, %rcx
    jb .Lpq

    # alpha = rr / pq   (kept in %xmm3)
    movsd 80(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movapd %xmm1, %xmm3

    # x += alpha p ; r -= alpha q ; rrnew = r.r (in %xmm2)
    mov 48(%rsp), %rsi         # x
    mov 64(%rsp), %rdi         # p
    mov 72(%rsp), %r8          # q
    mov 56(%rsp), %r9          # r
    mov 24(%rsp), %rdx
    xorpd %xmm2, %xmm2
    xor %rcx, %rcx
.Lupd:
    movsd (%rdi,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    addsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    movsd (%r8,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rcx,8)
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    inc %rcx
    cmp %rdx, %rcx
    jb .Lupd

    # beta = rrnew / rr  (kept in %xmm3)
    movapd %xmm2, %xmm1
    divsd 80(%rsp), %xmm1
    movapd %xmm1, %xmm3

    # p = r + beta p
    mov 64(%rsp), %rdi         # p
    mov 56(%rsp), %rsi         # r
    mov 24(%rsp), %rdx
    xor %rcx, %rcx
.Lpup:
    movsd (%rdi,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    addsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    cmp %rdx, %rcx
    jb .Lpup

    movsd %xmm2, 80(%rsp)      # rr = rrnew

    subq $1, 32(%rsp)
    jnz .Liter

.Ldone:
    movsd 80(%rsp), %xmm0      # return r.r of final residual

    add $104, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
