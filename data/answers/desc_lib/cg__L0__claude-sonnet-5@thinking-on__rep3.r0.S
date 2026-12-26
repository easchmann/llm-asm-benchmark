# x86-64 GNU assembler (AT&T syntax) implementation of:
#   double cg(long nx, long ny, long nz, long iters,
#             const double *b, double *x, double *work)
#
# SysV AMD64 calling convention.
# No calls to any other function are made.

    .section .rodata
    .align 8
six_const:
    .double 6.0

    #-----------------------------------------------------------
    # INITPASS VPTR, UPTR, CNT :  V[0..CNT-1] = 6 * U[0..CNT-1]
    # VPTR, UPTR, CNT are advanced/consumed (CNT ends at 0).
    #-----------------------------------------------------------
    .macro INITPASS VPTR, UPTR, CNT
    testq   \CNT, \CNT
    jz      .Lidone\@
.Liloop\@:
    movsd   (\UPTR), %xmm0
    mulsd   six_const(%rip), %xmm0
    movsd   %xmm0, (\VPTR)
    addq    $8, \UPTR
    addq    $8, \VPTR
    decq    \CNT
    jnz     .Liloop\@
.Lidone\@:
    .endm

    #-----------------------------------------------------------
    # SUBPASS VPTR, UPTR, CNT :  V[i] -= U[i]  for i = 0..CNT-1
    #-----------------------------------------------------------
    .macro SUBPASS VPTR, UPTR, CNT
    testq   \CNT, \CNT
    jz      .Lsdone\@
.Lsloop\@:
    movsd   (\VPTR), %xmm0
    subsd   (\UPTR), %xmm0
    movsd   %xmm0, (\VPTR)
    addq    $8, \UPTR
    addq    $8, \VPTR
    decq    \CNT
    jnz     .Lsloop\@
.Lsdone\@:
    .endm

    #-----------------------------------------------------------
    # APPLY SRC :  computes q[c] = 6*SRC[c] - neighbours(SRC)[c]
    # for all grid points, writing into q (register %r11).
    # Uses nx=%r12, ny=%r13, nz=%r14 ; scratch: rax,rcx,rdx,rsi,rdi,r8
    #-----------------------------------------------------------
    .macro APPLY SRC
    xorq    %rdx, %rdx          # row_off = 0
    xorq    %rax, %rax          # i = 0
.Lai\@:
    cmpq    %r12, %rax
    jge     .Laidone\@
    xorq    %rcx, %rcx          # j = 0
.Laj\@:
    cmpq    %r13, %rcx
    jge     .Lajdone\@

    # init pass: v = 6*u
    leaq    (%r11,%rdx), %rsi
    leaq    (\SRC,%rdx), %rdi
    movq    %r14, %r8
    INITPASS %rsi, %rdi, %r8

    # k-1 neighbour pass : v[k] -= u[k-1] for k=1..nz-1
    movq    %r14, %r8
    decq    %r8
    leaq    8(%r11,%rdx), %rsi
    leaq    (\SRC,%rdx), %rdi
    SUBPASS %rsi, %rdi, %r8

    # k+1 neighbour pass : v[k] -= u[k+1] for k=0..nz-2
    movq    %r14, %r8
    decq    %r8
    leaq    (%r11,%rdx), %rsi
    leaq    8(\SRC,%rdx), %rdi
    SUBPASS %rsi, %rdi, %r8

    # i-1 neighbour pass (only if i > 0)
    testq   %rax, %rax
    jz      .LnoA\@
    movq    %r13, %r8
    imulq   %r14, %r8
    shlq    $3, %r8              # r8 = SI = ny*nz*8
    leaq    (\SRC,%rdx), %rdi
    subq    %r8, %rdi
    movq    %r14, %r8
    leaq    (%r11,%rdx), %rsi
    SUBPASS %rsi, %rdi, %r8
.LnoA\@:

    # i+1 neighbour pass (only if i < nx-1)
    leaq    1(%rax), %r8
    cmpq    %r12, %r8
    jge     .LnoB\@
    movq    %r13, %r8
    imulq   %r14, %r8
    shlq    $3, %r8
    leaq    (\SRC,%rdx), %rdi
    addq    %r8, %rdi
    movq    %r14, %r8
    leaq    (%r11,%rdx), %rsi
    SUBPASS %rsi, %rdi, %r8
.LnoB\@:

    # j-1 neighbour pass (only if j > 0)
    testq   %rcx, %rcx
    jz      .LnoC\@
    movq    %r14, %r8
    shlq    $3, %r8              # r8 = SJ = nz*8
    leaq    (\SRC,%rdx), %rdi
    subq    %r8, %rdi
    movq    %r14, %r8
    leaq    (%r11,%rdx), %rsi
    SUBPASS %rsi, %rdi, %r8
.LnoC\@:

    # j+1 neighbour pass (only if j < ny-1)
    leaq    1(%rcx), %r8
    cmpq    %r13, %r8
    jge     .LnoD\@
    movq    %r14, %r8
    shlq    $3, %r8
    leaq    (\SRC,%rdx), %rdi
    addq    %r8, %rdi
    movq    %r14, %r8
    leaq    (%r11,%rdx), %rsi
    SUBPASS %rsi, %rdi, %r8
.LnoD\@:

    leaq    (%rdx,%r14,8), %rdx   # row_off += nz*8
    incq    %rcx
    jmp     .Laj\@
.Lajdone\@:
    incq    %rax
    jmp     .Lai\@
.Laidone\@:
    .endm

    #-----------------------------------------------------------
    # DOT APTR, BPTR, ACC : ACC = sum_i A[i]*B[i], n = %r15
    # scratch: rax, rcx, xmm0
    #-----------------------------------------------------------
    .macro DOT APTR, BPTR, ACC
    xorps   \ACC, \ACC
    movq    %r15, %rax
    shlq    $3, %rax
    xorq    %rcx, %rcx
    testq   %rax, %rax
    jz      .Lddone\@
.Ldloop\@:
    movsd   (\APTR,%rcx), %xmm0
    mulsd   (\BPTR,%rcx), %xmm0
    addsd   %xmm0, \ACC
    addq    $8, %rcx
    cmpq    %rax, %rcx
    jl      .Ldloop\@
.Lddone\@:
    .endm

    #-----------------------------------------------------------
    # AXPY1 ALPHA : x[i] += ALPHA*p[i] ; r[i] -= ALPHA*q[i]
    # uses x=%r9, p=%r10, q=%r11, r=%rbp, n=%r15
    #-----------------------------------------------------------
    .macro AXPY1 ALPHA
    movq    %r15, %rax
    shlq    $3, %rax
    xorq    %rcx, %rcx
    testq   %rax, %rax
    jz      .La1done\@
.La1loop\@:
    movsd   (%r10,%rcx), %xmm0
    mulsd   \ALPHA, %xmm0
    movsd   (%r9,%rcx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rcx)

    movsd   (%r11,%rcx), %xmm0
    mulsd   \ALPHA, %xmm0
    movsd   (%rbp,%rcx), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbp,%rcx)

    addq    $8, %rcx
    cmpq    %rax, %rcx
    jl      .La1loop\@
.La1done\@:
    .endm

    #-----------------------------------------------------------
    # PUPDATE BETA : p[i] = r[i] + BETA*p[i]
    # uses p=%r10, r=%rbp, n=%r15
    #-----------------------------------------------------------
    .macro PUPDATE BETA
    movq    %r15, %rax
    shlq    $3, %rax
    xorq    %rcx, %rcx
    testq   %rax, %rax
    jz      .Lp2done\@
.Lp2loop\@:
    movsd   (%r10,%rcx), %xmm0
    mulsd   \BETA, %xmm0
    movsd   (%rbp,%rcx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx)
    addq    $8, %rcx
    cmpq    %rax, %rcx
    jl      .Lp2loop\@
.Lp2done\@:
    .endm

    .text
    .globl cg
    .type cg, @function
cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r12        # nx
    movq    %rsi, %r13        # ny
    movq    %rdx, %r14        # nz
    movq    %rcx, %rbx        # iters
    movq    %r8, (%rsp)       # save b
    # %r9 already holds x

    movq    %r12, %r15
    imulq   %r13, %r15
    imulq   %r14, %r15        # n = nx*ny*nz

    movq    72(%rsp), %rax    # work (7th stack arg)
    movq    %rax, %rbp        # r_ptr = work
    leaq    (%rax,%r15,8), %r10   # p_ptr = work + n
    leaq    (%r10,%r15,8), %r11   # q_ptr = work + 2n

    APPLY   %r9                # q = apply(x)

    movq    (%rsp), %rax       # b
    movq    %r15, %rcx
    shlq    $3, %rcx
    xorq    %rdx, %rdx
    testq   %rcx, %rcx
    jz      .Lresdone
.Lresloop:
    movsd   (%rax,%rdx), %xmm0
    movsd   (%r11,%rdx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbp,%rdx)
    movsd   %xmm0, (%r10,%rdx)
    addq    $8, %rdx
    cmpq    %rcx, %rdx
    jl      .Lresloop
.Lresdone:

    DOT     %rbp, %rbp, %xmm15   # rr = dot(r,r)

.Louter:
    testq   %rbx, %rbx
    jz      .Louterdone

    APPLY   %r10                 # q = apply(p)
    DOT     %r10, %r11, %xmm14   # xmm14 = dot(p,q)
    movapd  %xmm15, %xmm13
    divsd   %xmm14, %xmm13       # alpha = rr / dot(p,q)
    AXPY1   %xmm13

    DOT     %rbp, %rbp, %xmm14   # rr_new = dot(r,r)
    movapd  %xmm14, %xmm12
    divsd   %xmm15, %xmm12       # beta = rr_new / rr
    movapd  %xmm14, %xmm15       # rr = rr_new
    PUPDATE %xmm12

    decq    %rbx
    jmp     .Louter
.Louterdone:

    movapd  %xmm15, %xmm0

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size cg, .-cg
