# =============================================================================
#  jacobi2d : 5-point Jacobi stencil, two half-steps per time step
#
#      void jacobi2d(long tsteps, long n, double *A, double *B)
#
#  A[i][j] / B[i][j] live at index i*n + j (row-major, 8-byte doubles).
#  Per time step:
#      B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#      A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
#  for 1 <= i, j <= n-2.  Border rows/columns of both arrays are never
#  written (they act as fixed boundaries).
#
#  Calling convention: System V AMD64
#      %rdi = tsteps    %rsi = n    %rdx = A    %rcx = B
#
#  Inner loop: AVX (VEX), four doubles per iteration; leftover interior
#  columns are done with scalar AVX double arithmetic.
# =============================================================================
        .text

# ---------------------------------------------------------------------------
# SWEEP src, dst -- one full update pass:  dst[i][j] <- stencil(src) for all
# interior (i, j).  Register usage inside the expansion:
#
#     %r8  = &src[i-1][0]   (row above)      %r11 = &dst[i][0]
#     %r9  = &src[i][0]                      %rax = byte offset of column j
#     %r10 = &src[i+1][0]   (row below)      %rsi = interior rows remaining
#
# Constants prepared by jacobi2d (never clobbered inside the expansion):
#     %r13 = byte offset of the first column handled by the scalar loop
#     %rbx = 8*(n-2)  (first column past the interior, in bytes)
#     %r14 = row stride in bytes (8*n)
#     %r15 = n-2 (number of interior rows / columns)
#     %xmm15/%ymm15 = 0.2
#
# %rdx, %rcx (A, B) and %rdi (tsteps) are left untouched.
# ---------------------------------------------------------------------------
        .macro SWEEP src, dst
        mov     %r15, %rsi                # number of interior rows (n-2)
        mov     \src, %r8                 # r8  -> src row 0
        lea     (\src,%r14), %r9          # r9  -> src row 1
        lea     (%r9,%r14), %r10          # r10 -> src row 2
        lea     (\dst,%r14), %r11         # r11 -> dst row 1

1:      mov     $8, %eax                  # j = 1 -> byte offset 8
        jmp     3f

2:      vmovupd (%r9,%rax), %ymm0         # src[i][j .. j+3]
        vmovupd -8(%r9,%rax), %ymm1       # src[i][j-1 .. j+2]
        vmovupd 8(%r9,%rax), %ymm2        # src[i][j+1 .. j+4]
        vmovupd (%r8,%rax), %ymm3         # src[i-1][j .. j+3]
        vmovupd (%r10,%rax), %ymm4        # src[i+1][j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0       # + A[i][j-1 ...]
        vaddpd  %ymm2, %ymm0, %ymm0       # + A[i][j+1 ...]
        vaddpd  %ymm4, %ymm0, %ymm0       # + A[i+1][j ...]
        vaddpd  %ymm3, %ymm0, %ymm0       # + A[i-1][j ...]
        vmulpd  %ymm15, %ymm0, %ymm0      # * 0.2
        vmovupd %ymm0, (%r11,%rax)        # dst[i][j .. j+3]
        add     $32, %rax

3:      cmp     %r13, %rax                # vector loop over interior columns
        jb      2b

        mov     %r13, %rax                # columns not covered by vector loop
4:      cmp     %rbx, %rax
        ja      5f
        vmovsd  (%r9,%rax), %xmm0           # src[i][j]
        vaddsd  -8(%r9,%rax), %xmm0, %xmm0  # + src[i][j-1]
        vaddsd  8(%r9,%rax), %xmm0, %xmm0   # + src[i][j+1]
        vaddsd  (%r10,%rax), %xmm0, %xmm0   # + src[i+1][j]
        vaddsd  (%r8,%rax), %xmm0, %xmm0    # + src[i-1][j]
        vmulsd  %xmm15, %xmm0, %xmm0        # * 0.2
        vmovsd  %xmm0, (%r11,%rax)          # dst[i][j]
        add     $8, %rax
        jmp     4b

5:      add     %r14, %r8                 # advance to next interior row
        add     %r14, %r9
        add     %r14, %r10
        add     %r14, %r11
        dec     %rsi
        jnz     1b
        .endm

        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        push    %rbx
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r14
        shl     $3, %r14                  # r14 = 8*n : row stride in bytes
        lea     -2(%rsi), %r15            # r15 = n-2 : interior rows/cols

        test    %rdi, %rdi                # tsteps <= 0 -> nothing to do
        jle     .Ldone
        test    %r15, %r15                # n <= 2 -> no interior points
        jle     .Ldone

        mov     %r15, %rbx
        shl     $3, %rbx                  # rbx = 8*(n-2) : end of interior columns
        mov     %r15, %r13
        shr     $2, %r13                  # number of whole 4-wide blocks per row
        shl     $5, %r13
        add     $8, %r13                  # r13 = 8 + 32*((n-2)/4) : scalar start
        vbroadcastsd .LC020(%rip), %ymm15 # ymm15 = 0.2 in all lanes

.Ltime_step:
        SWEEP   %rdx, %rcx                # B[i][j] <- 5-point stencil of A
        SWEEP   %rcx, %rdx                # A[i][j] <- 5-point stencil of B
        dec     %rdi
        jnz     .Ltime_step

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

# 0.2 as a double, broadcast once into all four lanes of %ymm15 at entry.
        .section .rodata
        .balign 32
.LC020:
        .double 0.2, 0.2, 0.2, 0.2
