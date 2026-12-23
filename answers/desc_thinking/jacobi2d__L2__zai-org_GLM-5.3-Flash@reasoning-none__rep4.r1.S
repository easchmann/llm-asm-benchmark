# =============================================================================
# jacobi2d.S -- 2-D 5-point Jacobi stencil.
# call-id: 354243
#
#   void jacobi2d(long tsteps, long n, double *A, double *B);
#
# A and B are n x n row-major double matrices (element (i,j) at i*n+j).
# For every time step:
#     for 1 <= i,j <= n-2:
#         B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#     for 1 <= i,j <= n-2:
#         A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# Border rows/columns of both arrays are read but never written.
#
# GNU assembler (AT&T syntax), x86-64 Linux, System V AMD64 ABI.
# Uses AVX (256-bit); no AVX-512; no function calls.
#
# NOTE: a YMM register holds FOUR 64-bit doubles (256 bits / 64),
# so a vector chunk covers 4 columns = 32 bytes.
# =============================================================================

        .section .rodata
        .align  32
.Lcst02:                                # 0.2 in every lane (low xmm = 0.2)
        .double 0.2, 0.2, 0.2, 0.2
        .double 0.2, 0.2, 0.2, 0.2

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function

# -----------------------------------------------------------------------------
# JACOBI_PASS  src, dst : one complete sweep over the interior
#
#   dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                   + src[i+1][j] + src[i-1][j])       for 1 <= i,j <= n-2
#
# \src / \dst : registers holding the source / destination base pointers.
#
# Set up by the caller before each expansion:
#       %r14   = 8*n   (row stride in bytes)
#       %r15   = n-2   (number of interior rows and of interior columns)
#       %ymm15 = 0.2 broadcast
#
# A YMM register holds 4 doubles, so each vector chunk covers 4 columns
# (32 bytes) and the scalar tail handles (n-2) & 3 leftover columns.
#
# Clobbers: %r8-%r11, %rax, %rcx, %rdx, %rsi, %ymm0, flags.
# -----------------------------------------------------------------------------
.macro  JACOBI_PASS src, dst
        mov     \src, %r8               # src row i-1   (starts at row 0)
        lea     (\src, %r14), %r9       # src row i     (starts at row 1)
        lea     (\src, %r14, 2), %r10   # src row i+1   (starts at row 2)
        lea     (\dst, %r14), %r11      # dst row i     (starts at row 1)
        mov     %r15, %rax              # interior row counter
        test    %r15, %r15
        jle     .Lskip\@                # n <= 2: no interior points
.Lrow\@:
        mov     $8, %rdx                # byte offset of interior column 1
        mov     %r15, %rsi              # interior column count (n-2)
        shr     $2, %rsi                # 4-wide (YMM) vector chunks per row
        mov     %r15, %rcx
        and     $3, %rcx                # leftover scalar columns per row
        test    %rsi, %rsi
        je      .Ltail\@
        .p2align 4
.Lvec\@:
        vmovupd   (%r9,%rdx),  %ymm0          # src[i][j .. j+3]
        vaddpd  -8(%r9,%rdx),  %ymm0, %ymm0   # + src[i][j-1 .. j+2]
        vaddpd   8(%r9,%rdx),  %ymm0, %ymm0   # + src[i][j+1 .. j+4]
        vaddpd    (%r10,%rdx), %ymm0, %ymm0   # + src[i+1][j .. j+3]
        vaddpd    (%r8,%rdx),  %ymm0, %ymm0   # + src[i-1][j .. j+3]
        vmulpd    %ymm15,      %ymm0, %ymm0   # * 0.2
        vmovupd   %ymm0,  (%r11,%rdx)         # dst[i][j .. j+3]
        add      $32, %rdx                    # 4 doubles = 32 bytes
        dec      %rsi
        jne      .Lvec\@
.Ltail\@:
        test     %rcx, %rcx
        je       .Lrowend\@
.Lscl\@:
        vmovsd    (%r9,%rdx),  %xmm0          # src[i][j]
        vaddsd  -8(%r9,%rdx),  %xmm0, %xmm0   # + src[i][j-1]
        vaddsd   8(%r9,%rdx),  %xmm0, %xmm0   # + src[i][j+1]
        vaddsd    (%r10,%rdx), %xmm0, %xmm0   # + src[i+1][j]
        vaddsd    (%r8,%rdx),  %xmm0, %xmm0   # + src[i-1][j]
        vmulsd    %xmm15,      %xmm0, %xmm0   # * 0.2
        vmovsd    %xmm0,  (%r11,%rdx)         # dst[i][j]
        add      $8, %rdx
        dec      %rcx
        jne      .Lscl\@
.Lrowend\@:
        add     %r14, %r8               # advance all four row pointers
        add     %r14, %r9
        add     %r14, %r10
        add     %r14, %r11
        dec     %rax
        jne     .Lrow\@
.Lskip\@:
.endm

# -----------------------------------------------------------------------------
# void jacobi2d(long tsteps, long n, double *A, double *B)
#                  %rdi        %rsi      %rdx       %rcx
# -----------------------------------------------------------------------------
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r12              # %r12 = A
        mov     %rcx, %r13              # %r13 = B
        mov     %rsi, %rbp              # %rbp = n
        mov     %rdi, %rbx              # %rbx = remaining time steps
        mov     %rbp, %r14
        shl     $3, %r14                # %r14 = 8*n (row stride in bytes)
        mov     %rbp, %r15
        sub     $2, %r15                # %r15 = n-2 (interior rows/cols)

        vmovupd .Lcst02(%rip), %ymm15   # %ymm15 = 0.2 broadcast

        test    %rbx, %rbx
        jle     .Ldone                  # tsteps <= 0: nothing to do
.Ltstep:
        JACOBI_PASS %r12, %r13          # pass 1: B = 0.2 * stencil(A)
        JACOBI_PASS %r13, %r12          # pass 2: A = 0.2 * stencil(new B)
        dec     %rbx
        jne     .Ltstep
.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
