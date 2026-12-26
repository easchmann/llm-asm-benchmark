# cg.S - Conjugate-gradient solver for the 7-point Laplacian stencil.
# x86-64 System V, GNU as, AT&T syntax. Scalar SSE2 only; no calls.
#
# Register use inside the function:
#   rbx = r (residual), rbp = p (search direction), r12 = n,
#   r13 = x, r14 = b, r15 = remaining iterations.
# Stack locals (relative to rsp after the prologue):
#   0 = nx, 8 = ny, 16 = nz, 24 = q pointer, 32 = ny*nz,
#   40 = rr (double)

        .text

# APPLY src, dst : v = A*u on an nx x ny x nz grid.
#   Uses rax, r8-r11, xmm0. Preserves all callee-saved registers.
        .macro APPLY src, dst
        xorl    %r8d, %r8d                  # i = 0
        xorl    %r11d, %r11d                # c = 0 (linear index)
.Lap_i\@:
        cmpq    0(%rsp), %r8
        jge     .Lap_end\@
        xorl    %r9d, %r9d                  # j = 0
.Lap_j\@:
        cmpq    8(%rsp), %r9
        jge     .Lap_inext\@
        xorl    %r10d, %r10d                # k = 0
.Lap_k\@:
        cmpq    16(%rsp), %r10
        jge     .Lap_jnext\@

        movsd   .LC6(%rip), %xmm0           # s = 6.0 * u[c]
        mulsd   (\src,%r11,8), %xmm0

        # i > 0 : s -= u[c - ny*nz]
        testq   %r8, %r8
        je      .Lap_a\@
        movq    %r11, %rax
        subq    32(%rsp), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_a\@:
        # i < nx-1 : s -= u[c + ny*nz]
        leaq    1(%r8), %rax
        cmpq    0(%rsp), %rax
        jge     .Lap_b\@
        movq    %r11, %rax
        addq    32(%rsp), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_b\@:
        # j > 0 : s -= u[c - nz]
        testq   %r9, %r9
        je      .Lap_c\@
        movq    %r11, %rax
        subq    16(%rsp), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_c\@:
        # j < ny-1 : s -= u[c + nz]
        leaq    1(%r9), %rax
        cmpq    8(%rsp), %rax
        jge     .Lap_d\@
        movq    %r11, %rax
        addq    16(%rsp), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_d\@:
        # k > 0 : s -= u[c - 1]
        testq   %r10, %r10
        je      .Lap_e\@
        leaq    -1(%r11), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_e\@:
        # k < nz-1 : s -= u[c + 1]
        leaq    1(%r10), %rax
        cmpq    16(%rsp), %rax
        jge     .Lap_f\@
        leaq    1(%r11), %rax
        subsd   (\src,%rax,8), %xmm0
.Lap_f\@:
        movsd   %xmm0, (\dst,%r11,8)
        incq    %r11
        incq    %r10
        jmp     .Lap_k\@

.Lap_jnext\@:
        incq    %r9
        jmp     .Lap_j\@

.Lap_inext\@:
        incq    %r8
        jmp     .Lap_i\@

.Lap_end\@:
        .endm

# DOT a, b : result (sequential sum, same order as reference) in xmm0.
#   Uses rcx, r12 (= n), xmm0, xmm1.
        .macro DOT a, b
        xorpd   %xmm0, %xmm0
        xorl    %ecx, %ecx
.Ldot_l\@:
        cmpq    %r12, %rcx
        jge     .Ldot_e\@
        movsd   (\a,%rcx,8), %xmm1
        mulsd   (\b,%rcx,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Ldot_l\@
.Ldot_e\@:
        .endm

        .globl  cg
        .type   cg, @function
cg:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        movq    %rdi, 0(%rsp)               # nx
        movq    %rsi, 8(%rsp)               # ny
        movq    %rdx, 16(%rsp)              # nz
        movq    %rcx, %r15                  # iters
        movq    %r8, %r14                   # b
        movq    %r9, %r13                   # x
        movq    120(%rsp), %rbx             # work (7th argument)

        movq    0(%rsp), %r12
        imulq   8(%rsp), %r12
        imulq   16(%rsp), %r12              # n = nx*ny*nz
        movq    8(%rsp), %rax
        imulq   16(%rsp), %rax
        movq    %rax, 32(%rsp)              # ny*nz
        leaq    (%rbx,%r12,8), %rbp         # p = work + n
        leaq    (%rbp,%r12,8), %rax         # q = work + 2n
        movq    %rax, 24(%rsp)

        # q = A*x
        movq    24(%rsp), %rdx
        APPLY   %r13, %rdx

        # r = b - q ; p = r
        movq    24(%rsp), %rdx
        xorl    %ecx, %ecx
.Linit:
        cmpq    %r12, %rcx
        jge     .Linit_done
        movsd   (%r14,%rcx,8), %xmm0
        subsd   (%rdx,%rcx,8), %xmm0
        movsd   %xmm0, (%rbx,%rcx,8)
        movsd   %xmm0, (%rbp,%rcx,8)
        incq    %rcx
        jmp     .Linit
.Linit_done:

        # rr = dot(r, r)
        DOT     %rbx, %rbx
        movsd   %xmm0, 40(%rsp)

.Lmain:
        testq   %r15, %r15
        jz      .Ldone

        # q = A*p
        movq    24(%rsp), %rdx
        APPLY   %rbp, %rdx

        # alpha = rr / dot(p, q)
        movq    24(%rsp), %rdi
        DOT     %rbp, %rdi
        movsd   40(%rsp), %xmm1
        divsd   %xmm0, %xmm1                # xmm1 = rr / pq
        movapd  %xmm1, %xmm2                # xmm2 = alpha

        # x += alpha*p ; r -= alpha*q
        movq    24(%rsp), %rdx
        xorl    %ecx, %ecx
.Lxr:
        cmpq    %r12, %rcx
        jge     .Lxr_done
        movsd   (%rbp,%rcx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%r13,%rcx,8), %xmm0
        movsd   %xmm0, (%r13,%rcx,8)

        movsd   (%rdx,%rcx,8), %xmm1
        mulsd   %xmm2, %xmm1
        movsd   (%rbx,%rcx,8), %xmm3
        subsd   %xmm1, %xmm3
        movsd   %xmm3, (%rbx,%rcx,8)
        incq    %rcx
        jmp     .Lxr
.Lxr_done:

        # rr_new = dot(r, r); beta = rr_new / rr; rr = rr_new
        DOT     %rbx, %rbx                  # xmm0 = rr_new
        movsd   40(%rsp), %xmm1             # xmm1 = rr_old
        movsd   %xmm0, 40(%rsp)             # rr = rr_new
        divsd   %xmm1, %xmm0                # xmm0 = beta
        movapd  %xmm0, %xmm2                # xmm2 = beta

        # p = r + beta*p
        xorl    %ecx, %ecx
.Lpu:
        cmpq    %r12, %rcx
        jge     .Lpu_done
        movsd   (%rbp,%rcx,8), %xmm0
        mulsd   %xmm2, %xmm0
        addsd   (%rbx,%rcx,8), %xmm0
        movsd   %xmm0, (%rbp,%rcx,8)
        incq    %rcx
        jmp     .Lpu
.Lpu_done:

        decq    %r15
        jmp     .Lmain

.Ldone:
        movsd   40(%rsp), %xmm0             # return rr
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  8
.LC6:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
