# cg.S - Conjugate gradient for the 7-point Laplacian with zero Dirichlet boundary
# x86-64 Linux, System V ABI, GNU as (AT&T syntax)
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work layout: R = work[0..N), P = work[N..2N), AP = work[2N..3N), N = nx*ny*nz
#
# Stack frame (after 6 pushes and sub $80):
#   0: R pointer     8: P pointer    16: AP pointer
#  24: b pointer    32: x pointer    40: rr (r^T r)
#  48: alpha        56: beta         64: iterations remaining
#  72: N            136(%rsp) on entry-relative: 7th argument (work)

    .text
    .globl cg
    .type cg, @function

# MATVEC src_off, dst_off
#   Computes dst = A * src over the grid. src_off and dst_off are offsets
#   from %rsp of the stack slots holding the source and destination pointers.
#   Clobbers rax, rbx, rbp, rcx, rdx, rsi, rdi, r8, r10, r11, r12, xmm0, xmm1.
#   Reads nx, ny, nz from r13, r14, r15 (not modified).
    .macro MATVEC src, dst
    mov \src(%rsp), %r10            # r10 = source base
    mov \dst(%rsp), %r11            # r11 = destination base
    mov %r14, %rsi
    imul %r15, %rsi                 # rsi = stride_i = ny*nz
    mov %r15, %rdi                  # rdi = stride_j = nz
    xor %ebx, %ebx                  # i = 0
.Lmvi_\@:
    cmp %r13, %rbx
    jae .Lmvdone_\@
    xor %ebp, %ebp                  # j = 0
.Lmvj_\@:
    cmp %r14, %rbp
    jae .Lmviend_\@
    mov %rbx, %r8
    imul %r14, %r8
    add %rbp, %r8
    imul %r15, %r8                  # r8 = (i*ny + j)*nz
    xor %r12d, %r12d                # k = 0
.Lmvk_\@:
    cmp %r15, %r12
    jae .Lmvjnext_\@
    lea (%r8,%r12), %rax            # rax = idx
    movsd (%r10,%rax,8), %xmm0
    mulsd .LC6(%rip), %xmm0         # 6*u

    test %r12, %r12                 # k-1 neighbour
    jz .Lmvk1_\@
    movsd -8(%r10,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvk1_\@:
    lea -1(%r15), %rcx              # k+1 neighbour
    cmp %rcx, %r12
    jae .Lmvk2_\@
    movsd 8(%r10,%rax,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvk2_\@:
    test %rbp, %rbp                 # j-1 neighbour
    jz .Lmvj1_\@
    mov %rax, %rdx
    sub %rdi, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvj1_\@:
    lea -1(%r14), %rcx              # j+1 neighbour
    cmp %rcx, %rbp
    jae .Lmvj2_\@
    mov %rax, %rdx
    add %rdi, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvj2_\@:
    test %rbx, %rbx                 # i-1 neighbour
    jz .Lmvi1_\@
    mov %rax, %rdx
    sub %rsi, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvi1_\@:
    lea -1(%r13), %rcx              # i+1 neighbour
    cmp %rcx, %rbx
    jae .Lmvi2_\@
    mov %rax, %rdx
    add %rsi, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Lmvi2_\@:
    movsd %xmm0, (%r11,%rax,8)
    inc %r12
    jmp .Lmvk_\@
.Lmvjnext_\@:
    inc %rbp
    jmp .Lmvj_\@
.Lmviend_\@:
    inc %rbx
    jmp .Lmvi_\@
.Lmvdone_\@:
    .endm

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp

    mov %rdi, %r13                  # nx
    mov %rsi, %r14                  # ny
    mov %rdx, %r15                  # nz
    mov %rcx, 64(%rsp)              # iters
    mov %r8, 24(%rsp)               # b
    mov %r9, 32(%rsp)               # x

    mov %r13, %rax
    imul %r14, %rax
    imul %r15, %rax                 # rax = N
    mov %rax, 72(%rsp)

    mov 136(%rsp), %rdx             # work
    mov %rdx, 0(%rsp)               # R = work
    lea (%rdx,%rax,8), %rdx
    mov %rdx, 8(%rsp)               # P = work + N
    lea (%rdx,%rax,8), %rdx
    mov %rdx, 16(%rsp)              # AP = work + 2N

    # AP = A x0
    MATVEC 32, 16

    # r0 = b - A x0, p0 = r0, rr = r0^T r0
    xorpd %xmm3, %xmm3
    xor %ecx, %ecx
    mov 72(%rsp), %rdx
    mov 24(%rsp), %rsi              # b
    mov 16(%rsp), %rdi              # AP
    mov 0(%rsp), %r8                # R
    mov 8(%rsp), %r9                # P
.Linit:
    cmp %rdx, %rcx
    jae .Linit_done
    movsd (%rsi,%rcx,8), %xmm0
    subsd (%rdi,%rcx,8), %xmm0      # r = b - A x
    movsd %xmm0, (%r8,%rcx,8)
    movsd %xmm0, (%r9,%rcx,8)       # p = r
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm3
    inc %rcx
    jmp .Linit
.Linit_done:
    movsd %xmm3, 40(%rsp)           # rr

# Main CG loop
.Lloop:
    cmpq $0, 64(%rsp)
    je .Lret
    # If rr == 0 the residual is exactly zero: the iterate is stationary
    # (alpha would be 0/0), so stop.
    movsd 40(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lret

    # AP = A p
    MATVEC 8, 16

    # pAp = p^T AP
    xorpd %xmm2, %xmm2
    xor %ecx, %ecx
    mov 72(%rsp), %rdx
    mov 8(%rsp), %rsi               # P
    mov 16(%rsp), %rdi              # AP
.Lpap:
    cmp %rdx, %rcx
    jae .Lpap_done
    movsd (%rsi,%rcx,8), %xmm0
    mulsd (%rdi,%rcx,8), %xmm0
    addsd %xmm0, %xmm2
    inc %rcx
    jmp .Lpap
.Lpap_done:

    # alpha = rr / pAp
    movsd 40(%rsp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 48(%rsp)

    # x += alpha p; r -= alpha AP; rrn = r^T r
    xorpd %xmm4, %xmm4
    xor %ecx, %ecx
    mov 72(%rsp), %rdx
    mov 32(%rsp), %r8               # x
    mov 0(%rsp), %r9                # R
    mov 8(%rsp), %rsi               # P
    mov 16(%rsp), %rdi              # AP
.Lupd:
    cmp %rdx, %rcx
    jae .Lupd_done
    movsd (%rsi,%rcx,8), %xmm0      # p
    mulsd %xmm3, %xmm0              # alpha p
    addsd (%r8,%rcx,8), %xmm0       # x + alpha p
    movsd %xmm0, (%r8,%rcx,8)
    movsd (%rdi,%rcx,8), %xmm1      # AP
    mulsd %xmm3, %xmm1              # alpha AP
    movsd (%r9,%rcx,8), %xmm2       # r
    subsd %xmm1, %xmm2              # r - alpha AP
    movsd %xmm2, (%r9,%rcx,8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm4              # rrn += r^2
    inc %rcx
    jmp .Lupd
.Lupd_done:

    # beta = rrn / rr; rr = rrn
    movapd %xmm4, %xmm5
    divsd 40(%rsp), %xmm5
    movsd %xmm5, 56(%rsp)
    movsd %xmm4, 40(%rsp)

    # p = r + beta p
    movapd %xmm5, %xmm3
    xor %ecx, %ecx
    mov 72(%rsp), %rdx
    mov 0(%rsp), %r8                # R
    mov 8(%rsp), %rsi               # P
.Lpupd:
    cmp %rdx, %rcx
    jae .Lpupd_done
    movsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0              # beta p
    addsd (%r8,%rcx,8), %xmm0       # + r
    movsd %xmm0, (%rsi,%rcx,8)
    inc %rcx
    jmp .Lpupd
.Lpupd_done:

    decq 64(%rsp)
    jmp .Lloop

.Lret:
    movsd 40(%rsp), %xmm0           # return r_iters^T r_iters
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size cg, .-cg

    .section .rodata
    .align 8
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
