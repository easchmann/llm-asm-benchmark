# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# System V AMD64, GNU as, AT&T syntax. SSE2 scalar only, no calls.

    .text
    .globl cg
    .type  cg, @function

# ---------------------------------------------------------------
# STENCIL src, dst : dst = A(src)
#   rsi = src base, rdi = dst base
#   rax = i, rcx = j, rdx = k, r8 = linear index, r9/r10 temps
#   Frame: 0(%rsp)=nx, 8(%rsp)=ny, 16(%rsp)=nz, 32(%rsp)=ny*nz
# ---------------------------------------------------------------
    .macro STENCIL src, dst
    movq \src, %rsi
    movq \dst, %rdi
    xorl %eax, %eax
.Lsi\@:
    xorl %ecx, %ecx
.Lsj\@:
    xorl %edx, %edx
.Lsk\@:
    # r8 = (i*ny + j)*nz + k
    movq %rax, %r8
    imulq 8(%rsp), %r8
    addq %rcx, %r8
    imulq 16(%rsp), %r8
    addq %rdx, %r8

    movsd (%rsi,%r8,8), %xmm0
    mulsd .LC6(%rip), %xmm0          # 6*u

    # i-1 neighbour
    testq %rax, %rax
    jz .Lsa\@
    movq %r8, %r9
    subq 32(%rsp), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lsa\@:
    # i+1 neighbour
    leaq 1(%rax), %r10
    cmpq 0(%rsp), %r10
    jge .Lsb\@
    movq %r8, %r9
    addq 32(%rsp), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lsb\@:
    # j-1 neighbour
    testq %rcx, %rcx
    jz .Lsc\@
    movq %r8, %r9
    subq 16(%rsp), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lsc\@:
    # j+1 neighbour
    leaq 1(%rcx), %r10
    cmpq 8(%rsp), %r10
    jge .Lsd\@
    movq %r8, %r9
    addq 16(%rsp), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lsd\@:
    # k-1 neighbour
    testq %rdx, %rdx
    jz .Lse\@
    leaq -1(%r8), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lse\@:
    # k+1 neighbour
    leaq 1(%rdx), %r10
    cmpq 16(%rsp), %r10
    jge .Lsf\@
    leaq 1(%r8), %r9
    subsd (%rsi,%r9,8), %xmm0
.Lsf\@:
    movsd %xmm0, (%rdi,%r8,8)

    incq %rdx
    cmpq 16(%rsp), %rdx
    jl .Lsk\@
    incq %rcx
    cmpq 8(%rsp), %rcx
    jl .Lsj\@
    incq %rax
    cmpq 0(%rsp), %rax
    jl .Lsi\@
    .endm

# ---------------------------------------------------------------
# DOT a, b : xmm0 = sum_{t<N} a[t]*b[t]   (N in rbx)
#   clobbers xmm1, rax
# ---------------------------------------------------------------
    .macro DOT a, b
    xorpd %xmm0, %xmm0
    xorl %eax, %eax
.Ld\@:
    movsd (\a,%rax,8), %xmm1
    mulsd (\b,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    cmpq %rbx, %rax
    jb .Ld\@
    .endm

# ---------------------------------------------------------------
# cg
#   rbx = N, rbp = b, r15 = x, r12 = r, r13 = p, r14 = q
#   Frame (80 bytes): 0=nx 8=ny 16=nz 32=ny*nz 40=iters
#                     56=rr 64=alpha
# ---------------------------------------------------------------
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $80, %rsp

    movq %rdi, 0(%rsp)          # nx
    movq %rsi, 8(%rsp)          # ny
    movq %rdx, 16(%rsp)         # nz
    movq %rcx, 40(%rsp)         # iters
    movq %r8, %rbp              # b
    movq %r9, %r15              # x
    movq 136(%rsp), %r12        # work -> r

    movq 8(%rsp), %rax
    imulq 16(%rsp), %rax        # ny*nz
    movq %rax, 32(%rsp)         # strI
    imulq 0(%rsp), %rax         # N = nx*ny*nz
    movq %rax, %rbx             # N

    leaq (%r12,%rbx,8), %r13    # p = work + N
    leaq (%r13,%rbx,8), %r14    # q = work + 2N

    # r = A(x)
    STENCIL %r15, %r12

    # r = b - r
    xorl %eax, %eax
.Lsub:
    movsd (%rbp,%rax,8), %xmm0
    subsd (%r12,%rax,8), %xmm0
    movsd %xmm0, (%r12,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jb .Lsub

    # p = r
    xorl %eax, %eax
.Lcp:
    movsd (%r12,%rax,8), %xmm0
    movsd %xmm0, (%r13,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jb .Lcp

    # rr = r.r
    DOT %r12, %r12
    movsd %xmm0, 56(%rsp)

    cmpq $0, 40(%rsp)
    jle .Ldone

.Lloop:
    # q = A(p)
    STENCIL %r13, %r14

    # alpha = rr / (p.q)
    DOT %r13, %r14              # xmm0 = p.q
    movsd 56(%rsp), %xmm1       # rr
    divsd %xmm0, %xmm1          # xmm1 = rr/pq
    movapd %xmm1, %xmm2         # alpha

    # x += alpha*p ; r -= alpha*q
    xorl %eax, %eax
.Laxpy:
    movsd (%r13,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r15,%rax,8), %xmm3
    movsd %xmm3, (%r15,%rax,8)

    movsd (%r14,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r12,%rax,8), %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%rax,8)

    incq %rax
    cmpq %rbx, %rax
    jb .Laxpy

    # rr_new = r.r
    DOT %r12, %r12              # xmm0 = rr_new

    # beta = rr_new / rr
    movsd 56(%rsp), %xmm1       # rr_old
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2          # xmm2 = rr_new/rr

    # p = r + beta*p
    xorl %eax, %eax
.Lpupd:
    movsd (%r13,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r12,%rax,8), %xmm3
    movsd %xmm3, (%r13,%rax,8)
    incq %rax
    cmpq %rbx, %rax
    jb .Lpupd

    # rr = rr_new
    movsd %xmm0, 56(%rsp)

    decq 40(%rsp)
    jnz .Lloop

.Ldone:
    movsd 56(%rsp), %xmm0       # return rr

    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size cg, .-cg

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
