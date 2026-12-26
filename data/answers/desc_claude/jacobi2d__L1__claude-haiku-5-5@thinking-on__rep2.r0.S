/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Each time step is two sweeps: A->B, then B->A. The sweep direction is
 * handled by swapping the source and destination base pointers, so the
 * stencil code appears only once. The summation order matches the C
 * reference (left to right), so results should be bit-identical.
 *
 * Register use:
 *   rdi  sweeps remaining (2*tsteps)
 *   rdx  source base          rcx  destination base
 *   r8   row stride in bytes  rbx  -stride
 *   r9   interior count n-2   r10  row counter
 *   rsi  column counter       rax  source pointer (A[i][j])
 *   r11  destination pointer  xmm7 0.2
 */

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

jacobi2d:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx

    leaq    -2(%rsi), %r9            # r9 = n - 2 (interior rows and columns)
    movq    %rsi, %r8
    shlq    $3, %r8                  # r8 = n * 8 (row stride in bytes)
    movq    %r8, %rbx
    negq    %rbx                     # rbx = -stride
    leaq    (%rdi,%rdi), %rdi        # rdi = 2 * tsteps sweeps
    movsd   .Lc02(%rip), %xmm7       # xmm7 = 0.2

.Lsweep:
    leaq    8(%rdx,%r8), %rax        # rax = &src[1][1]
    leaq    8(%rcx,%r8), %r11        # r11 = &dst[1][1]
    movq    %r9, %r10                # row counter = n - 2

.Lrow:
    movq    %r9, %rsi                # column counter = n - 2

.Lcol:
    movsd   (%rax), %xmm0            # A[i][j]
    addsd   -8(%rax), %xmm0          # + A[i][j-1]
    addsd   8(%rax), %xmm0           # + A[i][j+1]
    addsd   (%rax,%r8), %xmm0        # + A[i+1][j]
    addsd   (%rax,%rbx), %xmm0       # + A[i-1][j]
    mulsd   %xmm7, %xmm0             # * 0.2
    movsd   %xmm0, (%r11)            # dst[i][j]

    addq    $8, %rax
    addq    $8, %r11
    decq    %rsi
    jnz     .Lcol

    # After the column loop, rax = &src[i][n-1].
    # Adding 16 bytes gives &src[i+1][1], since stride - (n-1)*8 + 8 = 16.
    addq    $16, %rax
    addq    $16, %r11
    decq    %r10
    jnz     .Lrow

    xchgq   %rdx, %rcx               # swap source and destination
    decq    %rdi
    jnz     .Lsweep

    popq    %rbx
.Lret:
    ret

    .size  jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
