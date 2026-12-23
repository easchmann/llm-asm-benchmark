# -----------------------------------------------------------------------------
# jacobi2d - two-sweep 5-point Jacobi stencil
#
#   void jacobi2d(long tsteps, long n, double *A, double *B)
#
# A and B are n x n row-major double matrices (element (i,j) at index i*n+j).
# Each time step performs:
#   for interior (i,j):  B[i][j] <- 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
#                                       + A[i+1][j] + A[i-1][j])
#   for interior (i,j):  A[i][j] <- 0.2*(B[i][j] + B[i][j-1] + B[i][j+1]
#                                       + B[i+1][j] + B[i-1][j])
# Border rows/columns of both arrays are never written.
#
# GNU assembler, AT&T syntax, System V x86-64 ABI.
# Main body uses AVX (256-bit); remainder handled with scalar AVX.
# No external function calls.  No AVX-512.
# -----------------------------------------------------------------------------
        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp

        mov     %rdi, %r12              # %r12 = tsteps
        mov     %rsi, %rbx              # %rbx = n
        cmp     $3, %rbx
        jl      .Ldone                  # n < 3: no interior points
        test    %r12, %r12
        jle     .Ldone                  # tsteps <= 0: nothing to do

        shl     $3, %rsi
        mov     %rsi, %r11              # %r11 = row stride in bytes = 8*n
        mov     %rdx, %r13              # %r13 = matrix A (source of sweep 1)
        mov     %rcx, %r14              # %r14 = matrix B (destination of sweep 1)

.Ltstep:
        # ---- sweep 1: B <- stencil(A) --------------------------------------
        lea     .Lret1(%rip), %r10
        jmp     .Lsweep
.Lret1:
        # ---- sweep 2: A <- stencil(B) --------------------------------------
        xchg    %r13, %r14              # source = B, destination = A
        lea     .Lret2(%rip), %r10
        jmp     .Lsweep
.Lret2:
        xchg    %r13, %r14              # restore %r13 = A, %r14 = B
        dec     %r12
        jne     .Ltstep

.Ldone:
        vzeroupper
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

# ---------------------------------------------------------------------------
# One sweep over the interior, with %r13 = source matrix, %r14 = destination:
#   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                      + src[i+1][j] + src[i-1][j]),   1 <= i,j <= n-2
#
# Loop registers:
#   %rsi = &src[i][j],   %r8 = &dst[i][j],
#   %r9  = &src[i-1][j] (row above), %rax = &src[i+1][j] (row below),
#   %rcx = vector blocks left in row, %rdx = scalar tail left in row,
#   %rdi = rows left, %r15 = full blocks per row, %rbp = tail per row,
#   %r10 = return label, %rbx = n, %r11 = 8*n.
# The addition order matches the C expression's left-to-right evaluation.
# ---------------------------------------------------------------------------
.Lsweep:
        lea     -2(%rbx), %rax          # w = n - 2 (interior width, >= 1)
        mov     %rax, %rcx
        shr     $2, %rcx
        mov     %rcx, %r15              # full 4-lane blocks per row
        and     $3, %eax
        mov     %rax, %rbp              # leftover doubles per row (w & 3)
        lea     -2(%rbx), %rdi          # number of interior rows

        lea     (%r13,%r11), %rsi
        add     $8, %rsi                # %rsi = &src[1][1]
        lea     (%r13,%r11,2), %rax
        add     $8, %rax                # %rax = &src[2][1]
        lea     8(%r13), %r9            # %r9  = &src[0][1]
        lea     (%r14,%r11), %r8
        add     $8, %r8                 # %r8  = &dst[1][1]

.Lrow:
        mov     %r15, %rcx
        test    %rcx, %rcx
        je      .Lrem
.Lvec:                                  # 4-wide AVX body
        vmovupd (%rsi), %ymm0           # centre:     src[i][j .. j+3]
        vmovupd -8(%rsi), %ymm1         # left:       src[i][j-1 .. j+2]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rsi), %ymm1          # right:      src[i][j+1 .. j+4]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax), %ymm1           # below:      src[i+1][j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r9), %ymm1            # above:      src[i-1][j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  .Lv02(%rip), %ymm0, %ymm0
        vmovupd %ymm0, (%r8)            # dst[i][j .. j+3]
        add     $32, %rsi
        add     $32, %r8
        add     $32, %r9
        add     $32, %rax
        dec     %rcx
        jne     .Lvec
.Lrem:                                  # 1-3 element scalar tail
        mov     %rbp, %rdx
        test    %rdx, %rdx
        je      .Lnextrow
.Lscal:
        vmovsd  (%rsi), %xmm0           # centre
        vaddsd  -8(%rsi), %xmm0, %xmm0  # + left
        vaddsd  8(%rsi), %xmm0, %xmm0   # + right
        vaddsd  (%rax), %xmm0, %xmm0    # + below
        vaddsd  (%r9), %xmm0, %xmm0     # + above
        vmulsd  .Ls02(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        add     $8, %rsi
        add     $8, %r8
        add     $8, %r9
        add     $8, %rax
        dec     %rdx
        jne     .Lscal
.Lnextrow:
        add     $16, %rsi               # this row consumed w*8 bytes, so
        add     $16, %r8                # +w*8 + 16 = 8*n = one full stride
        add     $16, %r9                # brings each pointer to the start
        add     $16, %rax               # of the next interior row
        dec     %rdi
        jne     .Lrow

        jmp     *%r10

        .size   jacobi2d, .-jacobi2d

# ---------------------------------------------------------------------------
        .section .rodata
        .p2align 5
.Lv02:                                  # 0.2 in every lane
        .double 0.2, 0.2, 0.2, 0.2
.Ls02:                                  # scalar 0.2 for the tail loop
        .double 0.2

        .section .note.GNU-stack,"",@progbits
