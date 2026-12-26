# ---------------------------------------------------------------------------
# jacobi2d.S -- 5-point 2D Jacobi stencil kernel, AVX (256-bit) vectorized.
#
# void jacobi2d(long tsteps, long n, double *A, double *B);
# System V AMD64 ABI:  tsteps -> rdi,  n -> rsi,  A -> rdx,  B -> rcx
#
# Equivalent C (border rows/cols are never written, A and B do not alias):
#     for (t = 0; t < tsteps; t++) {
#         for (i = 1; i <= n-2; i++)
#             for (j = 1; j <= n-2; j++)
#                 B[i][j] = 0.2*(A[i][j] + A[i-1][j] + A[i+1][j]
#                                             + A[i][j-1] + A[i][j+1]);
#         for (i = 1; i <= n-2; i++)
#             for (j = 1; j <= n-2; j++)
#                 A[i][j] = 0.2*(B[i][j] + B[i-1][j] + B[i+1][j]
#                                             + B[i][j-1] + B[i][j+1]);
#     }
#
# Implementation notes:
#   * One time step = two identical half-sweeps with the roles of A and B
#     exchanged, so the sweep body exists once and the two pointers are
#     swapped with xchg after every half-sweep.
#   * Row pointers (up / mid / down / out) slide by one row per iteration.
#   * The inner loop is vectorized 4 doubles at a time using unaligned
#     256-bit loads of the five stencil streams; a scalar tail handles the
#     (n-2)%4 leftover interior columns.  Every access stays inside the
#     matrix; only interior elements are stored.  Each SIMD lane follows
#     the same summation order as the scalar formula.
#   * AVX only (no AVX2, no AVX-512), no calls, no stack data.
# ---------------------------------------------------------------------------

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

    mov     %rdi, %r13                  # r13 = tsteps (time-loop counter)
    mov     %rsi, %r15
    shl     $3, %r15                    # r15 = n*8 = row stride in bytes
    vbroadcastsd .Lc02(%rip), %ymm4     # ymm4 / xmm4 = {0.2, ...}

    test    %r13, %r13
    jz      .Ldone

    lea     -2(%rsi), %rbx              # rbx = m = n-2 (interior columns)
    mov     %rbx, %r12
    and     $3, %r12                    # r12 = m % 4  (scalar tail columns)
    shr     $2, %rbx                    # rbx = m / 4  (vector iterations)

.Ltime:
    mov     $2, %rbp                    # rbp = 2 half-sweeps per time step

.Lsweep:                                # rdx = source matrix, rcx = destination
    mov     %rsi, %r14
    sub     $2, %r14                    # r14 = number of interior rows (n-2)
    mov     %rdx, %r8                   # r8  -> src row i-1  (starts at row 0)
    lea     (%rdx,%r15), %r9            # r9  -> src row i    (starts at row 1)
    lea     (%rdx,%r15,2), %r10         # r10 -> src row i+1  (starts at row 2)
    lea     (%rcx,%r15), %r11           # r11 -> dst row i    (starts at row 1)
    test    %r14, %r14
    jz      .Lswap

    .p2align 4
.Lrow:
    mov     $8, %rax                    # rax = byte offset of interior column 1
    mov     %rbx, %rdi                  # vector iteration count for this row
    test    %rdi, %rdi
    jz      .Ltail

    .p2align 4
.Lvec:
    vmovupd (%r9,%rax), %ymm0           # ymm0 = src[i]     [j .. j+3]
    vaddpd  (%r8,%rax), %ymm0, %ymm0    #       + src[i-1]  [j .. j+3]
    vaddpd  (%r10,%rax), %ymm0, %ymm0   #       + src[i+1]  [j .. j+3]
    vaddpd  -8(%r9,%rax), %ymm0, %ymm0  #       + src[i]    [j-1 .. j+2]
    vaddpd  8(%r9,%rax), %ymm0, %ymm0   #       + src[i]    [j+1 .. j+4]
    vmulpd  %ymm4, %ymm0, %ymm0         #       * 0.2
    vmovupd %ymm0, (%r11,%rax)          # dst[i] [j .. j+3]
    add     $32, %rax
    dec     %rdi
    jnz     .Lvec

.Ltail:
    mov     %r12, %rdi                  # scalar tail column count
    test    %rdi, %rdi
    jz      .Lroll

    .p2align 4
.Lscl:
    vmovsd  (%r9,%rax), %xmm0
    vaddsd  (%r8,%rax), %xmm0, %xmm0
    vaddsd  (%r10,%rax), %xmm0, %xmm0
    vaddsd  -8(%r9,%rax), %xmm0, %xmm0
    vaddsd  8(%r9,%rax), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0         # * 0.2 (xmm4 low lane = 0.2)
    vmovsd  %xmm0, (%r11,%rax)
    add     $8, %rax
    dec     %rdi
    jnz     .Lscl

.Lroll:
    mov     %r9, %r8                    # up   <- mid
    mov     %r10, %r9                   # mid  <- down
    add     %r15, %r10                  # down -> next row
    add     %r15, %r11                  # out  -> next row
    dec     %r14
    jnz     .Lrow

.Lswap:
    xchg    %rdx, %rcx                  # exchange roles of A and B
    dec     %rbp
    jnz     .Lsweep

    dec     %r13
    jnz     .Ltime

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d

# ------------------------------------------------------------------------
    .section .rodata
    .align  8
.Lc02:
    .double 0.2                         # the 0.2 stencil weight

    .section .note.GNU-stack,"",@progbits
