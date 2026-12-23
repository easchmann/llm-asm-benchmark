    .section .rodata
    .p2align 3
.LC_six:
    .double 6.0

    .text
    .globl cg
    .type cg, @function
cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp

    # Preserve the grid dimensions and iteration count.
    movq    %rdi, %r12              # nx
    movq    %rsi, %r13              # ny
    movq    %rdx, %r14              # nz
    movq    %rcx, -96(%rbp)         # remaining iterations
    movq    %r8,  -48(%rbp)         # b
    movq    %r9,  -56(%rbp)         # x

    # N = nx * ny * nz.
    movq    %r12, %r15
    imulq   %r13, %r15
    imulq   %r14, %r15

    # work is divided into r, p, and q = A*p, each of N doubles.
    movq    16(%rbp), %rax
    movq    %rax, -64(%rbp)         # r = work
    leaq    (%rax,%r15,8), %rdx
    movq    %rdx, -72(%rbp)         # p = work + N
    leaq    (%rdx,%r15,8), %rdx
    movq    %rdx, -80(%rbp)         # q = work + 2*N

    # Plane stride, in elements.
    movq    %r13, %rax
    imulq   %r14, %rax
    movq    %rax, -88(%rbp)         # ny*nz

    # q = A*x.
    movq    -56(%rbp), %rdi
    movq    -80(%rbp), %rsi
    call    .Lapply_laplacian

    # r = b - q, p = r, and rr = r.r.
    movq    -48(%rbp), %rsi         # b
    movq    -64(%rbp), %rdi         # r
    movq    -72(%rbp), %rdx         # p
    movq    -80(%rbp), %rcx         # q
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Linitial_residual:
    movsd   (%rsi,%rax,8), %xmm1
    subsd   (%rcx,%rax,8), %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    movsd   %xmm1, (%rdx,%rax,8)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jb      .Linitial_residual

    movsd   %xmm0, -104(%rbp)       # current r.r
    cmpq    $0, -96(%rbp)
    je      .Ldone

.Literation:
    # q = A*p.
    movq    -72(%rbp), %rdi
    movq    -80(%rbp), %rsi
    call    .Lapply_laplacian

    # denominator = p.q.
    movq    -72(%rbp), %rdx
    movq    -80(%rbp), %rcx
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Ldenominator_loop:
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jb      .Ldenominator_loop

    # alpha = rr / denominator, kept in xmm4 during the updates.
    movsd   -104(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm4

    # x += alpha*p, r -= alpha*q, and form the new r.r.
    movq    -56(%rbp), %rsi         # x
    movq    -64(%rbp), %rdi         # r
    movq    -72(%rbp), %rdx         # p
    movq    -80(%rbp), %rcx         # q
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Lupdate_loop:
    movsd   (%rsi,%rax,8), %xmm1
    movapd  %xmm4, %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)

    movsd   (%rdi,%rax,8), %xmm1
    movapd  %xmm4, %xmm2
    mulsd   (%rcx,%rax,8), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi,%rax,8)

    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %r15, %rax
    jb      .Lupdate_loop

    # Save new rr, then beta = new_rr / old_rr.
    movsd   %xmm0, -112(%rbp)
    divsd   -104(%rbp), %xmm0
    movapd  %xmm0, %xmm4            # beta

    # p = r + beta*p.
    xorl    %eax, %eax
.Ldirection_loop:
    movapd  %xmm4, %xmm0
    mulsd   (%rdx,%rax,8), %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jb      .Ldirection_loop

    movsd   -112(%rbp), %xmm0
    movsd   %xmm0, -104(%rbp)

    subq    $1, -96(%rbp)
    jnz     .Literation

.Ldone:
    movsd   -104(%rbp), %xmm0
    addq    $88, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # Local internal subroutine:
    #   rdi = input grid u
    #   rsi = output grid A*u
    # r12/r13/r14 hold nx/ny/nz, and -88(%rbp) holds ny*nz.
    # No storage outside the output grid is used.
.Lapply_laplacian:
    xorl    %r8d, %r8d              # i = 0
    xorl    %ebx, %ebx              # start index of plane i

.Lapply_i:
    movq    %rbx, %r11              # start index of row (i,j)
    xorl    %r9d, %r9d              # j = 0

.Lapply_j:
    xorl    %r10d, %r10d            # k = 0

.Lapply_k:
    leaq    (%r11,%r10), %rdx       # index = (i*ny+j)*nz+k
    movsd   (%rdi,%rdx,8), %xmm0
    mulsd   .LC_six(%rip), %xmm0

    # i-1 neighbour.
    testq   %r8, %r8
    je      .Lno_i_minus
    movq    %rdx, %rcx
    subq    -88(%rbp), %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_i_minus:

    # i+1 neighbour.
    leaq    1(%r8), %rax
    cmpq    %r12, %rax
    jae     .Lno_i_plus
    movq    %rdx, %rcx
    addq    -88(%rbp), %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_i_plus:

    # j-1 neighbour.
    testq   %r9, %r9
    je      .Lno_j_minus
    movq    %rdx, %rcx
    subq    %r14, %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_j_minus:

    # j+1 neighbour.
    leaq    1(%r9), %rax
    cmpq    %r13, %rax
    jae     .Lno_j_plus
    movq    %rdx, %rcx
    addq    %r14, %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_j_plus:

    # k-1 neighbour.
    testq   %r10, %r10
    je      .Lno_k_minus
    leaq    -1(%rdx), %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_k_minus:

    # k+1 neighbour.
    leaq    1(%r10), %rax
    cmpq    %r14, %rax
    jae     .Lno_k_plus
    leaq    1(%rdx), %rcx
    subsd   (%rdi,%rcx,8), %xmm0
.Lno_k_plus:

    movsd   %xmm0, (%rsi,%rdx,8)

    incq    %r10
    cmpq    %r14, %r10
    jb      .Lapply_k

    addq    %r14, %r11              # next j row
    incq    %r9
    cmpq    %r13, %r9
    jb      .Lapply_j

    addq    -88(%rbp), %rbx         # next i plane
    incq    %r8
    cmpq    %r12, %r8
    jb      .Lapply_i

    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
