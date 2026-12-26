/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 SysV AMD64 assembly implementation of a 2D Jacobi stencil.
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each of tsteps iterations performs, for interior points 1 <= i,j <= n-2:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * Border elements of A and B are never written.
 */
    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B

    cmpq    $1, %r15
    jl      .Lend

    movq    %r14, %rbx
    subq    $2, %rbx            # rbx = n-2 = last valid interior index
    cmpq    $1, %rbx
    jl      .Lend               # no interior points at all

    movq    %r15, %rbp          # rbp = remaining tsteps

.Lstep_loop:
    # Phase 1: B = f(A)
    movq    %r12, %rdi          # src = A
    movq    %r13, %rsi          # dst = B
    movq    %r14, %rdx          # n
    movq    %rbx, %rcx          # last_idx = n-2
    call    jphase

    # Phase 2: A = f(B)
    movq    %r13, %rdi          # src = B
    movq    %r12, %rsi          # dst = A
    movq    %r14, %rdx          # n
    movq    %rbx, %rcx          # last_idx = n-2
    call    jphase

    decq    %rbp
    jnz     .Lstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

/*
 * jphase(src, dst, n, last_idx):
 *   for i in [1, last_idx]:
 *     for j in [1, last_idx]:
 *       dst[i*n+j] = 0.2*(src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
 *                          + src[(i+1)*n+j] + src[(i-1)*n+j])
 *
 * Args:
 *   rdi = src
 *   rsi = dst
 *   rdx = n
 *   rcx = last_idx (== n-2)
 *
 * This is an internal helper (not part of the public ABI surface); it fully
 * preserves all callee-saved registers per the standard SysV convention so
 * it composes safely with the call sites above.
 */
jphase:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12           # r12 = src base
    movq    %rsi, %r13           # r13 = dst base
    movq    %rdx, %r14           # r14 = n
    movq    %rcx, %r15           # r15 = last_idx

    movsd   .Lconst_02(%rip), %xmm7
    unpcklpd %xmm7, %xmm7         # xmm7 = {0.2, 0.2}

    movq    $1, %rbx              # rbx = i, row index in [1, last_idx]

.Ljp_row_loop:
    cmpq    %r15, %rbx
    jg      .Ljp_row_done

    # Row element offsets
    movq    %rbx, %rax
    imulq   %r14, %rax            # rax = i*n
    movq    %rax, %r8
    subq    %r14, %r8             # r8 = (i-1)*n
    movq    %rax, %r9
    addq    %r14, %r9             # r9 = (i+1)*n

    # Byte pointers for this row: center, up, down (into src), and dst row.
    leaq    (%r12,%rax,8), %rcx   # rcx = &src[i*n]        (center row ptr)
    leaq    (%r12,%r8,8), %rdx    # rdx = &src[(i-1)*n]    (up row ptr)
    leaq    (%r12,%r9,8), %rsi    # rsi = &src[(i+1)*n]    (down row ptr)
    leaq    (%r13,%rax,8), %rdi   # rdi = &dst[i*n]        (dst row ptr)

    # Column loop: process j = 1 .. last_idx.
    # Pointers rcx/rdx/rsi/rdi currently point at column 0 of their rows;
    # advance them to column 1 (the first interior column) before the loop.
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi

    movq    %r15, %r10            # r10 = remaining columns count = last_idx
                                   # (columns 1..last_idx -> exactly last_idx of them)

.Ljp_col_loop:
    cmpq    $2, %r10
    jl      .Ljp_col_scalar

    # --- Vectorized path: 2 doubles at a time ---
    movupd  (%rcx), %xmm0          # center[j], center[j+1]
    movupd  -8(%rcx), %xmm1        # left: center[j-1], center[j]
    movupd  8(%rcx), %xmm2         # right: center[j+1], center[j+2]
    movupd  (%rdx), %xmm3          # up[j], up[j+1]
    movupd  (%rsi), %xmm4          # down[j], down[j+1]

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm0
    mulpd   %xmm7, %xmm0

    movupd  %xmm0, (%rdi)

    addq    $16, %rcx
    addq    $16, %rdx
    addq    $16, %rsi
    addq    $16, %rdi
    subq    $2, %r10
    jmp     .Ljp_col_loop

.Ljp_col_scalar:
    cmpq    $1, %r10
    jl      .Ljp_col_row_end

    movsd   (%rcx), %xmm0           # center
    movsd   -8(%rcx), %xmm1         # left
    addsd   %xmm1, %xmm0
    movsd   8(%rcx), %xmm1          # right
    addsd   %xmm1, %xmm0
    movsd   (%rdx), %xmm1           # up
    addsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm1           # down
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%rdi)

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r10
    jmp     .Ljp_col_scalar

.Ljp_col_row_end:
    incq    %rbx
    jmp     .Ljp_row_loop

.Ljp_row_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jphase, .-jphase

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2
